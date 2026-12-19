# Adaptive waterflood console in Shiny + bslib + shinychat.
#
# The same screen as the React page (#/flood), built the Shiny way, so the
# two can be compared side by side. It calls the SAME R functions
# (flood_overview, flood_ask, flood_decide, flood_feed) from the wellprod
# package; only the UI layer differs.
#
# What Shiny gives this page that plumber does not:
#   * streamed chat answers (shinychat renders text as it arrives)
#   * server push: when anyone endorses an action, every open session
#     updates at once (shared reactiveVal), no polling code
#   * rich chat messages: the agent's first message carries a plot, a
#     table and clickable suggestions
#
# The agent is rule-based by default (flood_ask), streamed word by word to
# show the streaming UI. Set ANTHROPIC_API_KEY to have Claude answer
# instead, from the same computed numbers (R/llm.R).
#
# Run from this folder:  shiny::runApp()
# Needs: shiny (>= 1.8), bslib, shinychat, coro, promises, later, httr2, pkgload.
library(shiny)
library(bslib)
library(shinychat)
pkgload::load_all("../..", export_all = FALSE, helpers = FALSE, attach_testthat = FALSE, quiet = TRUE)

# One value shared by every session in this R process. Bumping it after a
# decision re-renders the decision card, well list and feed in ALL open
# browsers: this is Shiny's websocket doing the push.
decisions_version <- reactiveVal(0)
last_decision <- reactiveVal(NULL)

chip <- function(id, label, choices, selected) {
  div(class = "chip", tags$label(`for` = id, label),
      selectInput(id, NULL, choices = choices, selected = selected, selectize = FALSE, width = "auto"))
}

glass_card <- function(title, ..., right = NULL, class = NULL) {
  card(class = paste("glass", class),
       card_header(class = "glass-head", tags$h2(title), right),
       card_body(...))
}

ui <- page_fillable(
  title = "Waterflood console (Shiny + shinychat)",
  theme = bs_theme(version = 5, bg = "#060a13", fg = "#e6ecf5", primary = "#338ced",
                   secondary = "#9887ef", base_font = font_collection("IBM Plex Sans", "system-ui", "sans-serif")),
  padding = c(14, 20), gap = 14,
  tags$head(tags$link(rel = "stylesheet", href = "glass.css")),

  div(class = "fl-header",
      div(class = "fl-brand",
          div(class = "fl-logo", span()),
          div(div(class = "fl-title", "Adaptive waterflood surveillance", tags$em("//"), "Sector N-7"),
              div(class = "fl-sub", "Shiny + bslib + shinychat · same R functions as the React page · simulated data"))),
      div(class = "fl-header-right", uiOutput("status_pill", inline = TRUE), uiOutput("user_chip", inline = TRUE))),

  div(class = "fl-chips",
      chip("asset", "Asset", c("Sector N-7" = "N-7"), "N-7"),
      chip("horizon", "Horizon", c("90 days" = 90, "180 days" = 180, "365 days" = 365), 180),
      chip("history", "History", c("90 days" = 90, "180 days" = 180, "365 days" = 365, "18 months" = 540), 180),
      chip("threshold", "Breakthrough at", c("70% WC" = 0.7, "80% WC" = 0.8, "90% WC" = 0.9), 0.8),
      chip("welltype", "Wells", c(All = "all", Producers = "producer", Injectors = "injector"), "all")),

  layout_columns(
    col_widths = c(4, 5, 3), fill = FALSE,
    div(class = "fl-col",
        glass_card("Sector map", right = span(class = "muted", "click a well to ask about it"),
                   plotOutput("map", height = 430, click = "map_click")),
        uiOutput("kpis"),
        glass_card("Production rate & water cut trend", right = span(class = "muted", "forecast dashed"),
                   plotOutput("trend", height = 300)),
        glass_card("Wells", uiOutput("wells"))),
    div(class = "fl-col fl-sticky",
        glass_card("Agentic interaction", class = "fl-agent",
                   right = uiOutput("agent_tag", inline = TRUE),
                   chat_ui("chat", height = "calc(100vh - 230px)", fill = TRUE,
                           placeholder = "Ask about the recommendation, a well (e.g. P-03), alternatives…"))),
    div(class = "fl-col fl-sticky",
        glass_card("Decision notifications & oversight", uiOutput("actions")),
        glass_card("Real-time activity", right = span(class = "fl-live", tags$i(), "pushed by the server"),
                   uiOutput("activity")))
  )
)

server <- function(input, output, session) {
  user <- session$user %||% "local-developer"   # Connect sets session$user
  convo <- reactiveVal(list())                  # conversation, for the LLM path

  params <- reactive(list(history_days = as.numeric(input$history),
                          horizon_days = as.numeric(input$horizon),
                          threshold = as.numeric(input$threshold)))
  ov <- reactive({
    decisions_version()                         # statuses depend on decisions
    p <- params()
    flood_overview(p$history_days, p$horizon_days, p$threshold)
  })

  output$status_pill <- renderUI({
    pending <- sum(vapply(flood_feed()$actions, function(a) a$status == "pending", logical(1)))
    decisions_version()
    span(class = "fl-pill", tags$i(), sprintf("Agent online · %d pending", pending))
  })
  output$user_chip <- renderUI(span(class = "fl-user", tags$b(toupper(substr(user, 1, 2))), user))
  output$agent_tag <- renderUI(span(class = "fl-tag", if (llm_available()) "Claude · from computed numbers"
                                                     else "Rule-based agent · streamed"))

  # ---- left column --------------------------------------------------------
  output$map <- renderPlot(plot_sector_map(ov(), input$welltype), bg = "transparent")
  output$trend <- renderPlot(plot_trend(ov()), bg = "transparent")
  output$kpis <- renderUI(kpi_boxes(ov()$kpis))
  output$wells <- renderUI(well_list(ov(), input$welltype))

  # ---- chat ---------------------------------------------------------------
  # A new recommendation (filters changed) restarts the conversation with a
  # rich opening message: text, a plot, a table and suggestion chips.
  # (Keyed on the filters only, so a decision does not wipe the chat.)
  observeEvent(params(), {
    chat_clear("chat")
    convo(list())
    chat_append("chat", opening_message(ov()))
  })

  answer <- function(question) {
    p <- params()
    stream <- if (llm_available()) {
      llm_stream(question, context = llm_context(ov()), history = convo())
    } else {
      word_stream(flood_ask(question, p$horizon_days, p$threshold)$text)
    }
    convo(c(convo(), list(list(role = "user", content = question))))
    # chat_append returns a promise with the full text once streaming ends
    promises::then(chat_append("chat", stream), function(text) {
      convo(c(convo(), list(list(role = "assistant", content = text))))
    })
  }

  observeEvent(input$chat_user_input, answer(input$chat_user_input))

  # Clicking a well on the map asks the agent about it.
  observeEvent(input$map_click, {
    w <- rbind(ov()$injectors[, c("well_id", "x", "y")], ov()$producers[, c("well_id", "x", "y")])
    hit <- nearPoints(w, input$map_click, xvar = "x", yvar = "y", threshold = 25, maxpoints = 1)
    if (nrow(hit)) {
      q <- sprintf("Tell me about %s", hit$well_id)
      chat_append("chat", q, role = "user")
      answer(q)
    }
  })

  # ---- oversight ----------------------------------------------------------
  output$actions <- renderUI({
    decisions_version()
    tagList(lapply(flood_feed()$actions, action_card))
  })

  output$activity <- renderUI({
    decisions_version()
    invalidateLater(10000)                     # picks up the telemetry heartbeat
    activity_list(flood_feed()$activity)
  })

  decide <- function(id, decision, reason = "") {
    tryCatch({
      flood_decide(id, decision, user = user, reason = reason)
      last_decision(list(id = id, decision = decision, user = user, token = runif(1)))
      decisions_version(decisions_version() + 1)
    }, error = function(e) showNotification(conditionMessage(e), type = "error"))
  }
  observeEvent(input$endorse, decide(input$endorse, "endorse"))
  observeEvent(input$override, showModal(modalDialog(
    title = paste("Override", input$override),
    textAreaInput("override_reason", "Reason (required, kept in the audit trail)", width = "100%", rows = 3),
    footer = tagList(modalButton("Cancel"), actionButton("confirm_override", "Confirm override", class = "btn-warning")),
    easyClose = TRUE, class = "glass-modal")))
  observeEvent(input$confirm_override, {
    if (!nzchar(trimws(input$override_reason))) {
      showNotification("An override needs a reason.", type = "warning")
      return()
    }
    removeModal()
    decide(input$override, "override", input$override_reason)
  })

  # Every session hears about every decision, as it happens.
  observeEvent(last_decision(), ignoreInit = TRUE, {
    d <- last_decision()
    showNotification(sprintf("%s %s %s", d$user, if (d$decision == "endorse") "endorsed" else "overrode", d$id),
                     type = "message", duration = 6)
  })
}

shinyApp(ui, server)
