# Well production dashboard in Shiny + shiny.blueprint (dark theme).
#
# A deliberately richer interface than the minimal examples: navbar with
# view buttons and drop-down menus, KPI cards with sparklines, a sidebar,
# tables with per-row action buttons, a drawer, a dialog, toasts, a
# clickable map and nine custom base-R plots across three views.
#
# Run from this folder:  shiny::runApp()
# Needs: shiny, shiny.blueprint (brings shiny.react), pkgload.
# Helpers live in R/ (sourced automatically by Shiny); styles in www/.
# The wellprod package is loaded from the repo root: the SAME analysis
# functions the React + plumber app uses.
library(shiny)
library(shiny.blueprint)
pkgload::load_all("../..", export_all = FALSE, helpers = FALSE, attach_testthat = FALSE, quiet = TRUE)

VIEWS <- list(
  overview  = list(label = "Overview",      icon = "dashboard"),
  well      = list(label = "Well analysis", icon = "timeline-line-chart"),
  portfolio = list(label = "Portfolio",     icon = "grouped-bar-chart")
)
MODELS <- c("hyperbolic", "exponential", "harmonic")

field_options <- c(
  list(list(value = "ALL", label = "All fields")),
  lapply(sort(unique(wells()$field)), function(f) list(value = f, label = f))
)

# A drop-down menu in the navbar: a Popover whose content is a Menu.
nav_menu <- function(text, icon, ...) {
  Popover(
    content = Menu(...),
    placement = "bottom-start",
    usePortal = FALSE,
    minimal = TRUE,
    Button(minimal = TRUE, icon = icon, rightIcon = "caret-down", text = text)
  )
}

# Show a block only when the server's current view matches.
view_panel <- function(view, ...) {
  conditionalPanel(sprintf("output.view === '%s'", view), ...)
}

# ---- UI ------------------------------------------------------------------------
ui <- tags$div(
  class = "bp5-dark app",
  tags$head(
    tags$link(rel = "stylesheet", href = "app.css"),
    tags$script(src = "app.js")
  ),

  Navbar(
    NavbarGroup(
      NavbarHeading(tags$b("PRODUCTION SURVEILLANCE")),
      NavbarDivider(),
      reactOutput("nav_views")                       # view buttons (active state from server)
    ),
    NavbarGroup(
      align = "right",
      nav_menu("Data", "database",
        MenuItem(icon = "refresh", text = "Reload data", onClick = triggerEvent("reload")),
        MenuDivider(title = "Export"),
        MenuItem(icon = "th", text = "Well list (CSV)", onClick = triggerEvent("export_wells")),
        MenuItem(icon = "th-list", text = "Selected well production (CSV)", onClick = triggerEvent("export_prod"))
      ),
      nav_menu("View", "eye-open",
        lapply(names(VIEWS), function(v)
          MenuItem(icon = VIEWS[[v]]$icon, text = VIEWS[[v]]$label, onClick = send("nav", v)))
      ),
      nav_menu("Help", "help",
        MenuItem(icon = "info-sign", text = "About this demo", onClick = triggerEvent("about")),
        MenuItem(icon = "share", text = "Blueprint documentation",
                 href = "https://blueprintjs.com/docs/", target = "_blank")
      ),
      NavbarDivider(),
      Tag(minimal = TRUE, icon = "time", "data as of Nov 2026")
    )
  ),

  tags$div(
    class = "layout",

    # ---- sidebar ----
    tags$aside(
      class = "sidebar",
      Card(
        tags$span(class = "label", style = "margin-top:0", "Field"),
        HTMLSelect.shinyInput("field", value = "ALL", options = field_options, fill = TRUE),
        tags$span(class = "label", "Well"),
        reactOutput("well_select")
      ),
      Card(className = "snapshot", uiOutput("snapshot")),
      Callout(
        intent = "primary", icon = "info-sign", title = "Shiny + Blueprint",
        tags$span(class = "muted",
          "Every control is a Blueprint React component; every change is a round trip ",
          "to this R session.")
      )
    ),

    # ---- main ----
    tags$main(
      class = "main",

      view_panel("overview",
        uiOutput("kpis"),
        tags$div(
          class = "grid-2-wide",
          Card(section_title("Oil production by field"), plotOutput("field_stack", height = 320)),
          Card(section_title("Well map", Tag(minimal = TRUE, icon = "hand-up", "click a well")),
               plotOutput("map", height = 320, click = "map_click"))
        ),
        Card(section_title("Wells", reactOutput("table_note")), reactOutput("well_table"))
      ),

      view_panel("well",
        Card(
          reactOutput("well_header"),
          tags$div(
            class = "controls",
            tags$div(tags$span(class = "label", "Forecast horizon (years)"),
                     Slider.shinyInput("years", value = 10, min = 1, max = 30, stepSize = 1,
                                       labelValues = c(1, 5, 10, 15, 20, 25, 30))),
            tags$div(tags$span(class = "label", "Economic limit (bbl/d)"),
                     NumericInput.shinyInput("econ", value = 5, min = 0, stepSize = 1, fill = TRUE))
          )
        ),
        Card(
          tags$div(
            class = "grid-decline",
            tags$div(section_title("Decline curve"), plotOutput("decline", height = 340)),
            reactOutput("params")
          )
        ),
        tags$div(
          class = "grid-2",
          Card(section_title("Rate vs cumulative"), plotOutput("rate_cum", height = 260)),
          Card(section_title("Water cut vs cumulative"), plotOutput("water_cut", height = 260)),
          Card(section_title("Gas-oil ratio"), plotOutput("gor", height = 260)),
          Card(section_title("Producing days (last 36 months)"), plotOutput("days_on", height = 260))
        )
      ),

      view_panel("portfolio",
        tags$div(
          class = "grid-2",
          Card(section_title("Type curve (normalised oil rate)"), plotOutput("type_curve", height = 380)),
          Card(section_title("EUR by well", reactOutput("eur_note")), plotOutput("eur_bars", height = 380))
        ),
        Card(section_title("Field totals"), reactOutput("field_table"))
      )
    )
  ),

  reactOutput("drawer"),
  reactOutput("about_dialog"),
  tags$div(class = "hidden-downloads",
           downloadLink("dl_wells", "wells"), downloadLink("dl_prod", "production"))
)

# ---- server ------------------------------------------------------------------------
server <- function(input, output, session) {
  toaster <- Toaster$new(position = "top-right")

  # --- app state -----------------------------------------------------------
  view <- reactiveVal("overview")
  output$view <- renderText(view())
  outputOptions(output, "view", suspendWhenHidden = FALSE)
  observeEvent(input$nav, view(input$nav))

  data_version <- reactiveVal(0)
  field <- reactive(if (is.null(input$field) || input$field == "ALL") "" else input$field)
  field_wells <- reactive({ data_version(); well_summary(field()) })
  series <- reactive({ data_version(); field_series(field()) })

  selected <- reactiveVal(NULL)
  observeEvent(input$well, selected(input$well))
  observeEvent(field_wells(), {
    ids <- field_wells()$well_id
    if (is.null(selected()) || !(selected() %in% ids)) selected(ids[1])
  })
  well_info <- reactive(field_wells()[field_wells()$well_id == selected(), ])
  prod <- reactive({ req(selected()); well_production(selected()) })

  model <- reactive(input$model %||% "hyperbolic")
  years <- debounce(reactive(input$years %||% 10), 300)
  econ <- reactive({
    e <- suppressWarnings(as.numeric(input$econ))
    if (length(e) != 1 || is.na(e)) 0 else max(0, e)
  })
  decline <- reactive({
    req(selected())
    wellprod:::well_decline(selected(), model = model(), forecast_months = 12 * years(), econ_limit = econ())
  })

  # --- navbar ----------------------------------------------------------------
  output$nav_views <- renderReact({
    ButtonGroup(minimal = TRUE, lapply(names(VIEWS), function(v)
      Button(icon = VIEWS[[v]]$icon, text = VIEWS[[v]]$label, active = identical(view(), v),
             onClick = send("nav", v))))
  })

  observeEvent(input$reload, {
    t0 <- Sys.time()
    rm(list = ls(wellprod:::.cache), envir = wellprod:::.cache)   # drop cached data + indexes
    wellprod:::ensure_data()                                      # reload from source
    data_version(data_version() + 1)
    toaster$show(intent = "success", icon = "tick",
                 message = sprintf("Reloaded %d wells (%s monthly rows) in %.1f s",
                                   nrow(wells()), fmt(nrow(production_data())),
                                   as.numeric(difftime(Sys.time(), t0, units = "secs"))))
  })

  output$dl_wells <- downloadHandler(
    filename = function() sprintf("wells-%s.csv", if (nzchar(field())) gsub(" ", "-", field()) else "all"),
    content = function(file) utils::write.csv(field_wells(), file, row.names = FALSE)
  )
  output$dl_prod <- downloadHandler(
    filename = function() sprintf("production-%s.csv", selected()),
    content = function(file) utils::write.csv(prod(), file, row.names = FALSE)
  )
  # The links are hidden, and Shiny doesn't activate hidden outputs unless told to
  outputOptions(output, "dl_wells", suspendWhenHidden = FALSE)
  outputOptions(output, "dl_prod", suspendWhenHidden = FALSE)
  observeEvent(input$export_wells, session$sendCustomMessage("click-element", "dl_wells"))
  observeEvent(input$export_prod, session$sendCustomMessage("click-element", "dl_prod"))

  about_open <- reactiveVal(FALSE)
  observeEvent(input$about, about_open(TRUE))
  observeEvent(input$about_close, about_open(FALSE))
  output$about_dialog <- renderReact({
    Dialog(
      isOpen = about_open(), usePortal = FALSE, icon = "info-sign", title = "About this demo",
      onClose = triggerEvent("about_close"),
      tags$div(
        class = "bp5-dialog-body",
        tags$p("A Shiny app built from Blueprint React components (shiny.blueprint), ",
               "calling the same wellprod R functions as the React + plumber version."),
        tags$p("Menus, drawers, dialogs and toasts are React components; ",
               "every state change is still decided in R and sent back to the browser."),
        tags$p(class = "muted", "Demo data is simulated.")
      ),
      tags$div(class = "bp5-dialog-footer",
               tags$div(class = "bp5-dialog-footer-actions",
                        Button(intent = "primary", text = "Close", onClick = triggerEvent("about_close"))))
    )
  })

  # --- sidebar -------------------------------------------------------------------
  output$well_select <- renderReact({
    ids <- field_wells()$well_id
    HTMLSelect(options = lapply(ids, function(i) list(value = i, label = i)), value = selected(),
               fill = TRUE, onChange = set_input("well", ".target.value"))
  })

  output$snapshot <- renderUI({
    w <- well_info(); p <- prod()
    req(nrow(w) == 1)
    row <- function(k, v) tags$div(class = "snapshot-row", tags$span(k), tags$span(v))
    tagList(
      section_title(w$well_id, status_tag(w$status)),
      row("Field", w$field), row("Type", w$type),
      row("First production", w$first_prod),
      row("Oil rate", paste(fmt(w$last_oil_rate), "bbl/d")),
      row("Cumulative oil", paste(fmt_vol(w$cum_oil_bbl), "bbl")),
      sparkline_svg(utils::tail(p$oil_rate, 36), COL["oil"], width = 230, height = 44),
      tags$div(class = "muted", "oil rate, last 36 months")
    )
  })

  # --- overview ----------------------------------------------------------------
  output$kpis <- renderUI(kpi_row(series(), field_wells()))

  output$field_stack <- renderPlot(plot_field_stack(oil_by_field(field())), bg = "transparent")

  output$map <- renderPlot(plot_well_map(field_wells(), selected()), bg = "transparent")
  observeEvent(input$map_click, {
    hit <- nearPoints(field_wells(), input$map_click, xvar = "lon", yvar = "lat", threshold = 18, maxpoints = 1)
    if (nrow(hit) == 1) {
      selected(hit$well_id)
      toaster$show(intent = "primary", icon = "map-marker", timeout = 2000, key = "map-select",  # replaces, not stacks
                   message = sprintf("Selected %s (%s)", hit$well_id, hit$status))
    }
  })

  MAX_ROWS <- 25
  output$table_note <- renderReact({
    n <- nrow(field_wells())
    Tag(minimal = TRUE, if (n > MAX_ROWS) sprintf("top %d of %d by oil rate", MAX_ROWS, n) else sprintf("%d wells", n))
  })

  output$well_table <- renderReact({
    w <- field_wells()
    w <- utils::head(w[order(-w$last_oil_rate), ], MAX_ROWS)
    HTMLTable(
      compact = TRUE, striped = TRUE, interactive = TRUE,
      tags$thead(tags$tr(lapply(c("Well", "Status", "Field", "Type", "Oil bbl/d", "Gas Mcf/d",
                                  "WC %", "Cum oil", ""), tags$th))),
      tags$tbody(lapply(seq_len(nrow(w)), function(i) {
        r <- w[i, ]
        tags$tr(
          tags$td(if (identical(r$well_id, selected())) Tag(intent = "primary", r$well_id) else r$well_id),
          tags$td(status_tag(r$status)),
          tags$td(tags$span(class = "field-dot", style = sprintf("background:%s", FIELD_COL[[r$field]])), r$field),
          tags$td(r$type),
          tags$td(fmt(r$last_oil_rate)),
          tags$td(fmt(r$last_gas_rate)),
          tags$td(fmt(r$last_water_cut_pct, 1)),
          tags$td(fmt_vol(r$cum_oil_bbl)),
          tags$td(ButtonGroup(
            minimal = TRUE,
            Button(small = TRUE, icon = "timeline-line-chart", text = "Analyze", onClick = send("analyze", r$well_id)),
            Button(small = TRUE, icon = "info-sign", onClick = send("details", r$well_id))
          ))
        )
      }))
    )
  })

  observeEvent(input$analyze, { selected(input$analyze); view("well") })

  # --- drawer with well details -------------------------------------------------
  drawer_well <- reactiveVal(NULL)
  observeEvent(input$details, drawer_well(input$details))
  observeEvent(input$drawer_close, drawer_well(NULL))
  output$drawer <- renderReact({
    id <- drawer_well()
    w <- if (!is.null(id)) well_summary()[well_summary()$well_id == id, ] else NULL
    row <- function(k, v) tags$tr(tags$td(k), tags$td(tags$b(v)))
    Drawer(
      isOpen = !is.null(id), usePortal = FALSE, size = "380px",
      icon = "oil-field", title = if (!is.null(w)) paste(w$well_id, "·", w$well_name) else "",
      onClose = triggerEvent("drawer_close"),
      if (!is.null(w)) tags$div(
        class = "bp5-drawer-body", style = "padding: 16px",
        status_tag(w$status, large = TRUE),
        tags$br(), tags$br(),
        HTMLTable(compact = TRUE, tags$tbody(
          row("Field", w$field), row("Type", w$type),
          row("Lateral length", if (is.na(w$lateral_ft)) "–" else paste(fmt(w$lateral_ft), "ft")),
          row("First production", w$first_prod), row("Months on", w$months_on),
          row("Location", sprintf("%.3f, %.3f", w$lat, w$lon)),
          row("Peak oil rate", paste(fmt(w$peak_oil_rate), "bbl/d")),
          row("Last oil rate", paste(fmt(w$last_oil_rate), "bbl/d")),
          row("Cumulative oil", paste(fmt_vol(w$cum_oil_bbl), "bbl")),
          row("Cumulative gas", paste(fmt_vol(w$cum_gas_mcf), "Mcf")),
          row("Water cut", paste(fmt(w$last_water_cut_pct, 1), "%")),
          row("GOR", paste(fmt(w$last_gor, 2), "Mcf/bbl"))
        )),
        tags$br(),
        Button(intent = "primary", icon = "timeline-line-chart", text = "Open decline analysis",
               onClick = send("analyze", w$well_id))
      )
    )
  })
  observeEvent(input$analyze, drawer_well(NULL), priority = 1)

  # --- well analysis --------------------------------------------------------------
  output$well_header <- renderReact({
    w <- well_info(); req(nrow(w) == 1)
    tags$div(
      class = "toolbar",
      Button(minimal = TRUE, icon = "arrow-left", onClick = send("nav", "overview")),
      H3(w$well_id),
      status_tag(w$status),
      Tag(minimal = TRUE, w$field), Tag(minimal = TRUE, w$type),
      tags$div(class = "spacer"),
      tags$span(class = "muted", "Arps model"),
      ButtonGroup(lapply(MODELS, function(m)
        Button(text = tools::toTitleCase(m), active = identical(model(), m), onClick = send("model", m)))),
      Button(icon = "info-sign", text = "Details", onClick = send("details", w$well_id)),
      Button(icon = "export", text = "CSV", onClick = triggerEvent("export_prod"))
    )
  })

  output$decline <- renderPlot(plot_decline(decline(), model(), econ()), bg = "transparent")
  output$rate_cum <- renderPlot(plot_rate_cum(decline(), prod()), bg = "transparent")
  output$water_cut <- renderPlot(plot_water_cut(prod()), bg = "transparent")
  output$gor <- renderPlot(plot_gor(prod()), bg = "transparent")
  output$days_on <- renderPlot(plot_days_on(prod()), bg = "transparent")

  output$params <- renderReact({
    d <- decline()
    row <- function(label, value) tags$tr(tags$td(label), tags$td(tags$b(value)))
    tags$div(
      section_title("Fit & reserves"),
      HTMLTable(compact = TRUE, tags$tbody(
        row("qi", paste(fmt(d$params$qi), "bbl/d")),
        row("Di (1st-yr effective)", paste(fmt(d$params$di_annual_pct, 1), "%/yr")),
        row("b-factor", fmt(d$params$b, 2)),
        row("R² (log rate)", fmt(d$params$r_squared, 3)),
        row("Cumulative", paste(fmt_vol(d$cum_oil_bbl), "bbl")),
        row("Remaining", paste(fmt_vol(d$remaining_bbl), "bbl")),
        row("Forecast end", d$forecast_end %||% "below limit")
      )),
      tags$br(),
      Callout(intent = "success", icon = "oil-field", title = "EUR", paste(fmt_vol(d$eur_bbl), "bbl")),
      tags$br(),
      ProgressBar(value = d$cum_oil_bbl / d$eur_bbl, intent = "success", stripes = FALSE, animate = FALSE),
      tags$div(class = "muted", style = "margin-top:6px",
               sprintf("%s%% of EUR already produced", fmt(100 * d$cum_oil_bbl / d$eur_bbl)))
    )
  })

  # --- portfolio ------------------------------------------------------------------
  portfolio <- reactive({
    portfolio_eur(field_wells()$well_id, model(), 12 * years(), econ())
  })
  tc <- reactive(type_curve(field_wells()$well_id))

  output$type_curve <- renderPlot(plot_type_curve(tc(), selected()), bg = "transparent")
  output$eur_bars <- renderPlot(plot_eur_bars(portfolio(), selected()), bg = "transparent")
  output$eur_note <- renderReact(Tag(minimal = TRUE, sprintf("%s model · %d yr · limit %s bbl/d",
                                                                  model(), years(), fmt(econ()))))

  output$field_table <- renderReact({
    pe <- portfolio()
    w <- field_wells()
    pe$field <- w$field[match(pe$well_id, w$well_id)]
    rows <- lapply(split(seq_len(nrow(w)), w$field), function(i) {
      f <- w$field[i[1]]
      e <- pe[pe$field == f, ]
      tags$tr(
        tags$td(tags$span(class = "field-dot", style = sprintf("background:%s", FIELD_COL[[f]])), f),
        tags$td(length(i)),
        tags$td(sum(w$status[i] == "Low rate")),
        tags$td(fmt(sum(w$last_oil_rate[i]))),
        tags$td(fmt(sum(w$last_gas_rate[i]))),
        tags$td(fmt_vol(sum(w$cum_oil_bbl[i]))),
        tags$td(fmt_vol(sum(e$remaining))),
        tags$td(tags$b(fmt_vol(sum(e$eur)))),
        tags$td(fmt(stats::median(e$b), 2))
      )
    })
    HTMLTable(
      compact = TRUE, striped = TRUE,
      tags$thead(tags$tr(lapply(c("Field", "Wells", "Low rate", "Oil bbl/d", "Gas Mcf/d",
                                  "Cum oil", "Remaining", "EUR", "Median b"), tags$th))),
      tags$tbody(unname(rows))   # a named list would reach React as an object, not children
    )
  })
}

shinyApp(ui, server)
