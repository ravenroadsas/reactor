# Optional: let Claude answer, from the same computed numbers.
#
# Used only when ANTHROPIC_API_KEY is set (on Posit Connect: a content
# environment variable; it never reaches the browser). R has no official
# Anthropic SDK, so this is a plain HTTPS call to the Messages API with
# httr2, streamed as server-sent events.
#
# The model does not decide anything: flood_recommendation() does. Claude
# gets that result and the well table as JSON and is told to answer only
# from them. A person still endorses or overrides.

llm_available <- function() nzchar(Sys.getenv("ANTHROPIC_API_KEY"))

SYSTEM_PROMPT <- paste(
  "You are the surveillance assistant for a waterflood sector.",
  "Answer questions from reservoir and production engineers about the current recommendation and the wells,",
  "using only the facts in the JSON below, which an R model computed (capacitance-resistance model fit,",
  "logistic water-cut model, scenario forecasts). Quote numbers with their units.",
  "If the facts do not answer the question, say so and say which analysis would.",
  "Never invent wells, rates or dates. You do not take actions: an engineer endorses or overrides.",
  "Keep answers short: a few sentences, or a small markdown table when comparing options.")

# Facts for the model: the recommendation summary and the well table.
llm_context <- function(ov) {
  facts <- list(
    sector = ov$sector, kpis = ov$kpis, recommendation = ov$recommendation[names(ov$recommendation) != "message"],
    producers = ov$producers[, c("well_id", "oil_bopd", "liquid_bpd", "water_cut_pct", "bhp_psi", "crm_r2", "status")],
    injectors = ov$injectors[, c("well_id", "injection_bwpd", "status")],
    connectivity = list(injectors = ov$connectivity$injectors, producers = ov$connectivity$producers,
                        matrix = ov$connectivity$matrix, tau_days = ov$connectivity$tau))
  jsonlite::toJSON(facts, auto_unbox = TRUE, digits = 4, dataframe = "rows")
}

llm_request <- function(question, context, history) {
  messages <- c(history, list(list(role = "user", content = question)))
  httr2::request("https://api.anthropic.com/v1/messages") |>
    httr2::req_headers(
      `x-api-key` = Sys.getenv("ANTHROPIC_API_KEY"),
      `anthropic-version` = "2026-10-21",
      # if the model declines on policy grounds, the API retries on a fallback model
      `anthropic-beta` = "server-side-fallback-2026-07-01",
      .redact = "x-api-key") |>
    httr2::req_body_json(list(
      model = "claude-opus-5-5",
      max_tokens = 16000,
      stream = TRUE,
      thinking = list(type = "adaptive"),
      output_config = list(effort = "low"),   # chat-style Q&A over given facts
      fallbacks = "default",
      system = paste0(SYSTEM_PROMPT, "\n\nFacts (JSON):\n", context),
      messages = messages)) |>
    httr2::req_timeout(120)
}

# Async generator of text pieces (see pipe_stream() in streams.R).
llm_stream <- coro::async_generator(function(question, context, history) {
  resp <- httr2::req_perform_connection(llm_request(question, context, history))
  repeat {
    ev <- httr2::resp_stream_sse(resp)          # next server-sent event (NULL at the end)
    if (is.null(ev)) break
    d <- jsonlite::fromJSON(ev$data, simplifyVector = FALSE)
    if (identical(d$type, "content_block_delta") && identical(d$delta$type, "text_delta")) {
      yield(d$delta$text)
      await(delay(0))                           # let Shiny send it now
    } else if (identical(d$type, "message_delta") && identical(d$delta$stop_reason, "refusal")) {
      yield("\n\n*The model declined to answer this request.*")
    } else if (identical(d$type, "error")) {
      yield(paste0("\n\n*API error: ", d$error$message, "*"))
      break
    } else if (identical(d$type, "message_stop")) {
      break
    }
  }
  close(resp)
})
