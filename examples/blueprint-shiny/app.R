# shiny.blueprint example: the well dashboard as a Shiny app built from
# Blueprint (Palantir) React components, in Blueprint's dark theme.
#
# Run from this folder:  shiny::runApp()
# Needs: shiny, shiny.blueprint (which brings shiny.react), pkgload.
# The wellprod package is loaded from the repo root for data + analysis:
# the SAME R functions the React + plumber app calls.
#
# Compare with the React app in frontend/: same controls and results,
# but every interaction here is a round trip to this R session.
library(shiny)
library(shiny.blueprint)
pkgload::load_all("../..", export_all = FALSE, helpers = FALSE, attach_testthat = FALSE, quiet = TRUE)

`%||%` <- function(a, b) if (is.null(a)) b else a   # base R has it only from 4.4

COL <- c(oil = "#00a888", gas = "#e76624", water = "#338ced", fit = "#c3c9d1")

# For components rendered inside renderReact(): send a value from a React
# event back to Shiny. Same helper as in the shiny.blueprint examples.
set_input <- function(inputId, accessor = NULL) {
  JS(paste0("x => Shiny.setInputValue('", inputId, "', x", accessor, ")"))
}

fields <- sort(unique(wells()$field))
field_options <- c(
  list(list(value = "ALL", label = "All fields")),
  lapply(fields, function(f) list(value = f, label = f))
)

status_tag <- function(status) {
  Tag(
    minimal = TRUE,
    intent = switch(status, "Producing" = "success", "Low rate" = "warning", "Shut-in" = "danger", "none"),
    icon = switch(status, "Producing" = "tick-circle", "Low rate" = "warning-sign", "Shut-in" = "error", "help"),
    status
  )
}

kpi <- function(label, value, unit = NULL) {
  Card(
    className = "kpi",
    tags$div(class = "kpi-label", label),
    tags$div(class = "kpi-value", value, if (!is.null(unit)) tags$span(class = "kpi-unit", unit))
  )
}

fmt <- function(x, digits = 0) formatC(x, format = "f", digits = digits, big.mark = ",")
fmt_vol <- function(x) if (x >= 1e6) paste(fmt(x / 1e6, 2), "MM") else paste(fmt(x / 1e3, 1), "M")

# ---- UI -------------------------------------------------------------------
# Blueprint components are mixed freely with ordinary Shiny tags/outputs.
# The bp5-dark class switches every Blueprint component to the dark theme.
ui <- tags$div(
  class = "bp5-dark app",
  tags$head(tags$style(HTML("
    body { margin: 0; background: #111418; color: #d3d8de; font-family: system-ui, sans-serif; }
    .app { min-height: 100vh; }
    .content { max-width: 1360px; margin: 0 auto; padding: 16px 20px 32px; }
    .grid-controls { display: grid; grid-template-columns: 220px 1fr 260px 160px 140px; gap: 24px; align-items: end; }
    .kpis { display: grid; grid-template-columns: repeat(5, 1fr); gap: 12px; margin: 16px 0; }
    .kpi-label { font-size: 11px; letter-spacing: .1em; text-transform: uppercase; color: #abb3bf; }
    .kpi-value { font: 500 24px ui-monospace, Menlo, monospace; margin-top: 4px; }
    .kpi-unit { font-size: 11px; color: #abb3bf; margin-left: 6px; }
    .grid-2 { display: grid; grid-template-columns: 1fr 1fr; gap: 16px; margin-bottom: 16px; }
    .grid-decline { display: grid; grid-template-columns: 1fr 300px; gap: 16px; }
    .section-title { font-size: 12px; letter-spacing: .1em; text-transform: uppercase; color: #abb3bf; margin: 0 0 8px; }
    .bp5-html-table { width: 100%; font-variant-numeric: tabular-nums; }
    .label { display: block; font-size: 11px; letter-spacing: .1em; text-transform: uppercase; color: #abb3bf; margin-bottom: 6px; }
  "))),

  Navbar(
    NavbarGroup(
      NavbarHeading(tags$b("PRODUCTION SURVEILLANCE")),
      NavbarDivider(),
      Tag(minimal = TRUE, "Shiny + shiny.blueprint"),
      Tag(minimal = TRUE, intent = "primary", "same wellprod R package as the React app")
    ),
    NavbarGroup(align = "right", Tag(minimal = TRUE, icon = "time", "data as of Nov 2026"))
  ),

  tags$div(
    class = "content",
    Callout(
      intent = "primary", icon = "info-sign", title = "How this version works",
      "Every control below is a Blueprint React component, but the app is plain Shiny: ",
      "each change is sent to this R session, which recomputes and re-renders."
    ),
    tags$br(),

    Card(
      tags$div(
        class = "grid-controls",
        tags$div(tags$span(class = "label", "Field"),
                 HTMLSelect.shinyInput("field", value = "ALL", options = field_options, fill = TRUE)),
        tags$div(tags$span(class = "label", "Decline model"),
                 RadioGroup.shinyInput("model", value = "hyperbolic", inline = TRUE,
                   Radio(label = "Hyperbolic", value = "hyperbolic"),
                   Radio(label = "Exponential", value = "exponential"),
                   Radio(label = "Harmonic", value = "harmonic"))),
        tags$div(tags$span(class = "label", "Forecast horizon (years)"),
                 Slider.shinyInput("years", value = 10, min = 1, max = 30, stepSize = 1, labelStepSize = 5)),
        tags$div(tags$span(class = "label", "Economic limit (bbl/d)"),
                 NumericInput.shinyInput("econ", value = 5, min = 0, stepSize = 1, fill = TRUE)),
        tags$div(Switch.shinyInput("log", value = TRUE, label = "Log scale"))
      )
    ),

    reactOutput("kpis"),

    tags$div(
      class = "grid-2",
      Card(tags$div(class = "section-title", "Wells (latest month)"), reactOutput("table")),
      Card(tags$div(class = "section-title", "Field production"), plotOutput("field_plot", height = 330))
    ),

    Card(
      tags$div(class = "section-title", "Selected well"),
      reactOutput("well_select"),
      tags$br(),
      tags$div(
        class = "grid-decline",
        plotOutput("decline_plot", height = 360),
        reactOutput("params")
      )
    )
  )
)

# ---- server ---------------------------------------------------------------
server <- function(input, output, session) {
  field <- reactive(if (is.null(input$field) || input$field == "ALL") "" else input$field)
  field_wells <- reactive(well_summary(field()))

  # The well list depends on the field, and shiny.blueprint has no update*()
  # functions, so the selector is re-rendered from the server with the
  # current value (the pattern used in the package's own examples).
  selected <- reactiveVal(NULL)
  observeEvent(input$well, selected(input$well))
  observeEvent(field_wells(), {
    ids <- field_wells()$well_id
    if (is.null(selected()) || !(selected() %in% ids)) selected(ids[1])
  })

  output$well_select <- renderReact({
    ids <- field_wells()$well_id
    HTMLSelect(
      options = lapply(ids, function(i) list(value = i, label = i)),
      value = selected(),
      onChange = set_input("well", ".target.value")
    )
  })

  # Slider fires while dragging: wait until it settles before re-fitting.
  years <- debounce(reactive(input$years %||% 10), 300)
  econ <- reactive({ e <- suppressWarnings(as.numeric(input$econ)); if (length(e) != 1 || is.na(e)) 0 else max(0, e) })

  decline <- reactive({
    req(selected(), input$model)
    # The same function behind GET /api/wells/{id}/decline in the React app
    wellprod:::well_decline(selected(), model = input$model,
                            forecast_months = 12 * years(), econ_limit = econ())
  })

  output$kpis <- renderReact({
    w <- field_wells()
    tags$div(
      class = "kpis",
      kpi("Wells on line", paste0(sum(w$status != "Shut-in"), "/", nrow(w))),
      kpi("Oil rate", fmt(sum(w$last_oil_rate)), "BBL/D"),
      kpi("Gas rate", fmt(sum(w$last_gas_rate)), "MCF/D"),
      kpi("Water rate", fmt(sum(w$last_water_rate)), "BBL/D"),
      kpi("Cum. oil", fmt_vol(sum(w$cum_oil_bbl)), "BBL")
    )
  })

  output$table <- renderReact({
    w <- field_wells()
    HTMLTable(
      compact = TRUE, striped = TRUE,
      tags$thead(tags$tr(
        tags$th("Well"), tags$th("Status"), tags$th("Type"),
        tags$th("Oil bbl/d"), tags$th("Gas Mcf/d"), tags$th("WC %"), tags$th("Cum oil")
      )),
      tags$tbody(lapply(seq_len(nrow(w)), function(i) {
        r <- w[i, ]
        tags$tr(
          tags$td(if (identical(r$well_id, selected())) Tag(intent = "primary", r$well_id) else r$well_id),
          tags$td(status_tag(r$status)),
          tags$td(r$type),
          tags$td(fmt(r$last_oil_rate)),
          tags$td(fmt(r$last_gas_rate)),
          tags$td(fmt(r$last_water_cut_pct, 1)),
          tags$td(fmt_vol(r$cum_oil_bbl))
        )
      }))
    )
  })

  output$field_plot <- renderPlot({
    d <- wellprod:::field_production(field())
    d$date <- as.Date(d$date)
    log_y <- isTRUE(input$log)
    dark_par()
    par(mfrow = c(1, 2))   # one unit per chart: liquids (bbl) | gas (Mcf)
    ts_plot(d$date, d[, c("oil_bbl", "water_bbl")], COL[c("oil", "water")], log_y, "Liquids (bbl/month)")
    legend("bottomright", c("Oil", "Water"), col = COL[c("oil", "water")], lwd = 2, bty = "n", text.col = "#d3d8de")
    ts_plot(d$date, d[, "gas_mcf", drop = FALSE], COL["gas"], log_y, "Gas (Mcf/month)")
  }, bg = "transparent")

  output$decline_plot <- renderPlot({
    d <- decline()
    h <- d$history
    f <- d$forecast
    dates_h <- as.Date(h$date)
    dates_f <- as.Date(f$date)
    dark_par()
    ok <- h$oil_rate > 0
    plot(dates_h[ok], h$oil_rate[ok], log = "y", pch = 16, cex = .8, col = COL["oil"],
         xlim = range(c(dates_h, dates_f)), ylim = range(c(h$oil_rate[ok], f$rate, econ() + 1)),
         xlab = "", ylab = "Oil rate (bbl/d, log)", xaxt = "n", yaxt = "n")
    axis.Date(1, c(dates_h, dates_f))
    axis_y()
    lines(dates_h, h$fitted_rate, col = COL["fit"], lwd = 2)
    lines(dates_f, f$rate, col = COL["oil"], lwd = 2, lty = 2)
    legend("topright", c("Actual", paste("Arps fit:", input$model), "Forecast"),
           col = COL[c("oil", "fit", "oil")], pch = c(16, NA, NA), lty = c(NA, 1, 2), lwd = 2,
           bty = "n", text.col = "#d3d8de")
  }, bg = "transparent")

  output$params <- renderReact({
    d <- decline()
    row <- function(label, value) tags$tr(tags$td(label), tags$td(tags$b(value)))
    tags$div(
      HTMLTable(
        compact = TRUE,
        tags$tbody(
          row("qi", paste(fmt(d$params$qi), "bbl/d")),
          row("Di (1st-yr effective)", paste(fmt(d$params$di_annual_pct, 1), "%/yr")),
          row("b-factor", fmt(d$params$b, 2)),
          row("R² (log rate)", fmt(d$params$r_squared, 3)),
          row("Cumulative", paste(fmt_vol(d$cum_oil_bbl), "bbl")),
          row("Remaining", paste(fmt_vol(d$remaining_bbl), "bbl")),
          row("Forecast end", d$forecast_end %||% "below limit")
        )
      ),
      tags$br(),
      Callout(intent = "success", icon = "oil-field", title = "EUR", paste(fmt_vol(d$eur_bbl), "bbl"))
    )
  })
}

# One time series panel with readable (non-scientific) y labels
ts_plot <- function(date, y, cols, log_y, ylab) {
  y <- as.matrix(y)
  if (log_y) y[y <= 0] <- NA
  matplot(date, y, type = "l", lty = 1, lwd = 2, col = cols, log = if (log_y) "y" else "",
          xaxt = "n", yaxt = "n", xlab = "", ylab = ylab)
  axis.Date(1, date)
  axis_y()
}

axis_y <- function() {
  at <- axTicks(2)
  axis(2, at = at, labels = formatC(at, format = "d", big.mark = ","))
}

# Base graphics styled for the dark background
dark_par <- function() {
  par(bg = NA, fg = "#5f6b7c", col.axis = "#abb3bf", col.lab = "#abb3bf",
      mar = c(3, 6, 1, 1), mgp = c(4.3, .7, 0), las = 1, cex.axis = .85)
}

shinyApp(ui, server)
