# KPI cards with sparklines.
#
# These use Blueprint's CSS classes (bp5-card, bp5-elevation-1) on plain
# HTML rather than the React <Card> component: Blueprint can be used as a
# pure CSS design system too. The sparkline is a tiny inline SVG built in R:
# no chart library, no round-trip for drawing.

sparkline_svg <- function(y, color, width = 200, height = 34, pad = 3) {
  y <- y[is.finite(y)]
  if (length(y) < 2) return(HTML(""))
  x <- seq(pad, width - pad, length.out = length(y))
  rng <- range(y)
  if (diff(rng) == 0) rng <- rng + c(-1, 1)
  yy <- height - pad - (y - rng[1]) / diff(rng) * (height - 2 * pad)
  pts <- paste(sprintf("%.1f,%.1f", x, yy), collapse = " ")
  area <- sprintf("%.1f,%d %s %.1f,%d", x[1], height, pts, x[length(x)], height)
  HTML(sprintf(paste0(
    '<svg class="sparkline" width="%d" height="%d" viewBox="0 0 %d %d" role="img" aria-label="trend, last %d months">',
    '<polygon points="%s" fill="%s" fill-opacity="0.15"/>',
    '<polyline points="%s" fill="none" stroke="%s" stroke-width="1.6" stroke-linejoin="round"/>',
    '<circle cx="%.1f" cy="%.1f" r="2.6" fill="%s"/></svg>'),
    width, height, width, height, length(y), area, color, pts, color,
    x[length(x)], yy[length(yy)], color))
}

# delta: list(text = "...", dir = "up"/"down"/"flat")
kpi_card <- function(label, value, unit = NULL, series = NULL, color = TEXT_2, delta = NULL) {
  tags$div(
    class = "bp5-card bp5-elevation-1 kpi",
    tags$div(class = "kpi-label", label),
    tags$div(
      class = "kpi-row",
      tags$div(class = "kpi-value", value, if (!is.null(unit)) tags$span(class = "kpi-unit", unit)),
      if (!is.null(series)) sparkline_svg(series, color)
    ),
    if (!is.null(delta)) tags$div(
      class = paste("kpi-delta", delta$dir),
      switch(delta$dir, up = "\u25B2 ", down = "\u25BC ", "\u25AC "), delta$text
    )
  )
}

# Change vs 12 months earlier: relative (%) or absolute (for percentages)
yoy <- function(y, absolute = FALSE, unit = "%") {
  n <- length(y)
  if (n < 13 || !is.finite(y[n - 12]) || y[n - 12] == 0) return(NULL)
  d <- if (absolute) y[n] - y[n - 12] else 100 * (y[n] / y[n - 12] - 1)
  list(
    dir = if (abs(d) < 0.05) "flat" else if (d > 0) "up" else "down",
    text = sprintf("%s%s%s vs 12 mo ago", if (d > 0) "+" else "", fmt(d, 1), if (absolute) " pp" else unit)
  )
}

kpi_row <- function(s, wells) {
  last24 <- function(v) utils::tail(v, 24)
  n <- nrow(s)
  tags$div(
    class = "kpis",
    kpi_card("Oil rate", fmt(s$oil_rate[n]), "BBL/D", last24(s$oil_rate), COL["oil"], yoy(s$oil_rate)),
    kpi_card("Gas rate", fmt(s$gas_rate[n]), "MCF/D", last24(s$gas_rate), COL["gas"], yoy(s$gas_rate)),
    kpi_card("Water rate", fmt(s$water_rate[n]), "BBL/D", last24(s$water_rate), COL["water"], yoy(s$water_rate)),
    kpi_card("Water cut", fmt(s$water_cut[n], 1), "%", last24(s$water_cut), TEXT_2, yoy(s$water_cut, absolute = TRUE)),
    kpi_card("GOR", fmt(s$gor[n], 2), "MCF/BBL", last24(s$gor), TEXT_2, yoy(s$gor)),
    kpi_card("Wells on line", sprintf("%d/%d", sum(wells$status != "Shut-in"), nrow(wells)), NULL,
             last24(s$active_wells), TEXT_2, NULL)
  )
}
