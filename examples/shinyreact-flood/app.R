# Adaptive waterflood console with shinyreact: React UI, Shiny server.
#
# The third build of the same screen:
#   * React + plumber   (frontend/src/flood, served by the wellprod API)
#   * Shiny + shinychat (examples/shinychat-flood)
#   * React + Shiny     (this folder, with Posit's shinyreact package)
#
# The browser runs the SAME React components as the plumber version
# (imported from frontend/src/flood and compiled into www/ui.js). R calls
# the SAME functions from the wellprod package. What changes is the
# channel between them: Shiny's websocket instead of HTTP requests, so
#   * filters are Shiny inputs and the overview is a Shiny output
#     (reactive_output() sends any R value to React as JSON);
#   * chat answers are streamed piece by piece with send_message();
#   * a decision in one browser updates every open browser (server push),
#     with no polling code.
#
# Run from this folder:  shiny::runApp()
# Rebuild the UI after editing React code:  npm install && npm run build
# Needs: shiny (>= 1.13), shinyreact, coro, promises, later, jsonlite,
# pkgload, httr2 (only for the optional Claude path, see R/llm.R).
library(shiny)
library(shinyreact)
pkgload::load_all("../..", export_all = FALSE, helpers = FALSE, attach_testthat = FALSE, quiet = TRUE)

`%||%` <- function(x, y) if (is.null(x)) y else x

# Shared by every session in this R process: bumping it after a decision
# re-sends the feed and overview to ALL open browsers.
decisions_version <- reactiveVal(0)
last_decision <- reactiveVal(NULL)

# Serialize like the plumber API does (data frames as arrays of row
# objects, scalars unboxed), so the React components get the same JSON.
# Shiny inserts a "json" object as-is.
as_json <- function(x) {
  jsonlite::toJSON(x, auto_unbox = TRUE, na = "null", null = "null", digits = NA,
                   dataframe = "rows", POSIXt = "ISO8601")
}

ui <- page_react(title = "Waterflood console · shinyreact")   # serves www/ui.js + www/ui.css

server <- function(input, output, session) {
  user <- session$user %||% "local-developer"   # Connect sets session$user

  # Inputs are NULL until React sends its first value.
  params <- reactive(list(history_days = input$history_days %||% 180,
                          horizon_days = input$horizon_days %||% 180,
                          threshold = input$threshold %||% 0.8))
  ov <- reactive({
    decisions_version()                         # well statuses depend on decisions
    p <- params()
    flood_overview(p$history_days, p$horizon_days, p$threshold)
  })

  output$overview <- reactive_output({
    o <- ov()
    o$agent_tag <- if (llm_available()) "Claude · from computed numbers" else "Rule-based agent · streamed"
    as_json(o)
  })
  output$feed <- reactive_output({
    decisions_version()
    invalidateLater(10000)                      # picks up the telemetry heartbeat
    as_json(flood_feed())
  })
  output$user <- reactive_output(user)

  # ---- chat ---------------------------------------------------------------
  # React sends input$ask = {nonce, question, horizon_days, threshold}.
  # R answers with "chat_chunk" messages and one "chat_done" (same nonce).
  convo <- list()                               # conversation, for the LLM path
  observeEvent(input$ask, {
    a <- input$ask
    n <- a$nonce
    q <- substr(trimws(a$question %||% ""), 1, 500)
    if (!nzchar(q)) return()

    if (llm_available()) {
      gen <- llm_stream(q, context = llm_context(ov()), history = convo)
      final <- function(text) list(role = "agent", text = text, time = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
    } else {
      ans <- flood_ask(q, a$horizon_days %||% 180, a$threshold %||% 0.8)
      gen <- word_stream(ans$text)
      final <- function(text) ans
    }
    pipe_stream(session, n, gen) |>
      promises::then(function(text) {
        convo <<- c(convo, list(list(role = "user", content = q), list(role = "assistant", content = text)))
        send_message(session, "chat_done", list(nonce = n, message = as_json(final(text))))
      }) |>
      promises::catch(function(e) {
        send_message(session, "chat_done", list(nonce = n, message = as_json(final(
          paste("Error while answering:", conditionMessage(e))))))
      })
    invisible()
  })
  observeEvent(params(), convo <<- list())     # new recommendation, new conversation

  # ---- oversight ----------------------------------------------------------
  # React sends input$decide = {nonce, id, decision, reason}.
  observeEvent(input$decide, {
    d <- input$decide
    err <- tryCatch({
      flood_decide(d$id, d$decision, user = user, reason = d$reason %||% "")
      last_decision(list(id = d$id, decision = d$decision, user = user, token = runif(1)))
      decisions_version(decisions_version() + 1)
      NULL
    }, error = function(e) conditionMessage(e))
    send_message(session, "decide_result", list(nonce = d$nonce, error = err))
  })

  # Every session hears about every decision, as it happens.
  observeEvent(last_decision(), ignoreInit = TRUE, {
    d <- last_decision()
    send_message(session, "toast", list(text = sprintf(
      "%s %s %s", d$user, if (d$decision == "endorse") "endorsed" else "overrode", d$id)))
  })
}

shinyApp(ui, server)
