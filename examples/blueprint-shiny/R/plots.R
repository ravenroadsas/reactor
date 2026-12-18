# Custom base-R plots, styled for Blueprint's dark theme.
# Rules followed throughout: one unit per y-axis, legend whenever there is
# more than one series, readable (non-scientific) axis labels.

dark_par <- function(mar = c(3, 5.5, 1, 1)) {
  par(bg = NA, fg = "#5f6b7c", col.axis = TEXT_2, col.lab = TEXT_2, col.main = TEXT,
      mar = mar, mgp = c(4, .7, 0), las = 1, cex.axis = .85, tcl = -.3)
}

axis_y <- function(side = 2, digits = 0) {
  at <- axTicks(side)
  axis(side, at = at, labels = formatC(at, format = "f", digits = digits, big.mark = ","))
}

grid_y <- function() abline(h = axTicks(2), col = GRID, lwd = .6)

leg <- function(pos, labels, ...) legend(pos, labels, bty = "n", text.col = TEXT, cex = .85, ...)

smooth_trend <- function(x, y, df = 6) {
  ok <- is.finite(x) & is.finite(y)
  if (sum(ok) < 8) return(NULL)
  fit <- stats::smooth.spline(x[ok], y[ok], df = min(df, sum(ok) / 3))
  stats::predict(fit, seq(min(x[ok]), max(x[ok]), length.out = 200))
}

# ---- Overview -------------------------------------------------------------

plot_field_stack <- function(obf) {
  dark_par()
  m <- obf$rates
  cols <- FIELD_COL[colnames(m)]
  top <- apply(m, 1, sum)
  plot(obf$date, top, type = "n", ylim = c(0, max(top) * 1.05), xaxt = "n", yaxt = "n",
       xlab = "", ylab = "Oil rate (bbl/d)", xaxs = "i", yaxs = "i")
  grid_y()
  base <- rep(0, nrow(m))
  for (j in seq_len(ncol(m))) {
    upper <- base + m[, j]
    polygon(c(obf$date, rev(obf$date)), c(upper, rev(base)),
            col = adjustcolor(cols[j], .85), border = "#2f343c", lwd = 1.5)  # surface-coloured gap between bands
    base <- upper
  }
  axis.Date(1, obf$date); axis_y()
  leg("topleft", colnames(m), fill = adjustcolor(cols, .85), border = NA)
}

plot_well_map <- function(ws, selected) {
  dark_par(mar = c(3, 4, 1, 1))
  size <- 1 + 3.5 * sqrt(ws$cum_oil_bbl / max(ws$cum_oil_bbl))
  st <- STATUS[ws$status]
  plot(ws$lon, ws$lat, type = "n", xlab = "", ylab = "", asp = 1,
       xlim = range(ws$lon) + c(-.12, .12), ylim = range(ws$lat) + c(-.12, .12))
  abline(v = axTicks(1), h = axTicks(2), col = GRID, lwd = .5)
  # field labels at their centroids
  for (f in unique(ws$field)) {
    i <- ws$field == f
    text(mean(ws$lon[i]), max(ws$lat[i]) + .08, f, col = FIELD_COL[f], cex = .85, font = 2)
  }
  points(ws$lon, ws$lat, pch = vapply(st, `[[`, 0, "pch"), cex = size,
         bg = adjustcolor(vapply(st, `[[`, "", "col"), .75), col = "#2f343c", lwd = 1.5)
  s <- ws$well_id == selected
  if (any(s)) {
    points(ws$lon[s], ws$lat[s], pch = 21, cex = size[s] + 1.2, col = "white", lwd = 2)
    text(ws$lon[s], ws$lat[s], selected, pos = 4, offset = 1.2, col = "white", font = 2, cex = .85)
  }
  present <- names(STATUS)[names(STATUS) %in% ws$status]
  leg("bottomleft", c(present, "size = cumulative oil"),
      pch = c(vapply(STATUS[present], `[[`, 0, "pch"), NA),
      pt.bg = c(vapply(STATUS[present], `[[`, "", "col"), NA), col = "#2f343c", pt.cex = 1.6)
}

# ---- Well analysis ----------------------------------------------------------

plot_decline <- function(d, model, econ) {
  h <- d$history; f <- d$forecast
  dh <- as.Date(h$date); df <- as.Date(f$date)
  dark_par()
  ok <- h$oil_rate > 0
  plot(dh[ok], h$oil_rate[ok], log = "y", type = "n",
       xlim = range(c(dh, df)), ylim = range(c(h$oil_rate[ok], f$rate, max(econ, 1))),
       xlab = "", ylab = "Oil rate (bbl/d, log)", xaxt = "n", yaxt = "n")
  grid_y()
  if (econ > 0) {
    abline(h = econ, col = "#fbb315", lty = 3)
    text(max(c(dh, df)), econ, sprintf("economic limit %s bbl/d", fmt(econ)), adj = c(1, -.4), col = "#fbb315", cex = .75)
  }
  points(dh[ok], h$oil_rate[ok], pch = 16, cex = .8, col = COL["oil"])
  lines(dh, h$fitted_rate, col = COL["fit"], lwd = 2)
  lines(df, f$rate, col = COL["oil"], lwd = 2, lty = 2)
  axis.Date(1, c(dh, df)); axis_y()
  leg("topright", c("Actual", paste("Arps fit:", model), "Forecast"),
      col = COL[c("oil", "fit", "oil")], pch = c(16, NA, NA), lty = c(NA, 1, 2), lwd = 2)
}

# Rate vs cumulative: the classic reserves view; the forecast meets the
# x-axis at EUR.
plot_rate_cum <- function(d, p) {
  dark_par()
  cum_h <- cumsum(p$oil_bbl) / 1e3
  cum_f <- max(cum_h) + cumsum(d$forecast$rate * DAYS) / 1e3
  ok <- p$oil_rate > 0
  eur <- d$eur_bbl / 1e3
  plot(cum_h[ok], p$oil_rate[ok], log = "y", type = "n", xlim = c(0, eur * 1.08),
       ylim = range(c(p$oil_rate[ok], d$forecast$rate)), xlab = "", ylab = "Oil rate (bbl/d, log)", yaxt = "n")
  grid_y()
  points(cum_h[ok], p$oil_rate[ok], pch = 16, cex = .7, col = COL["oil"])
  lines(cum_f, d$forecast$rate, col = COL["oil"], lwd = 2, lty = 2)
  abline(v = eur, col = TEXT_2, lty = 3)
  text(eur, max(p$oil_rate), sprintf("EUR %s bbl", fmt_vol(d$eur_bbl)), pos = 2, col = TEXT, cex = .8)
  axis_y()
  mtext("Cumulative oil (Mbbl)", side = 1, line = 2, col = TEXT_2, cex = .8)
  leg("bottomleft", c("Actual", "Forecast"), col = COL["oil"], pch = c(16, NA), lty = c(NA, 2), lwd = 2)
}

plot_water_cut <- function(p) {
  dark_par()
  cum <- cumsum(p$oil_bbl) / 1e3
  wc <- 100 * p$water_bbl / pmax(1, p$water_bbl + p$oil_bbl)
  ok <- p$days_on > 0
  plot(cum[ok], wc[ok], ylim = c(0, 100), type = "n", xlab = "", ylab = "Water cut (%)")
  grid_y()
  points(cum[ok], wc[ok], pch = 16, cex = .7, col = adjustcolor(COL["water"], .7))
  s <- smooth_trend(cum[ok], wc[ok])
  if (!is.null(s)) lines(s, col = TEXT, lwd = 2)
  mtext("Cumulative oil (Mbbl)", side = 1, line = 2, col = TEXT_2, cex = .8)
  leg("bottomright", c("Monthly", "Spline trend"), col = c(COL["water"], TEXT), pch = c(16, NA), lty = c(NA, 1), lwd = 2)
}

plot_gor <- function(p) {
  dark_par()
  dt <- as.Date(p$date)
  gor <- ifelse(p$oil_bbl > 0, p$gas_mcf / p$oil_bbl, NA)
  plot(dt, gor, type = "n", xlab = "", ylab = "GOR (Mcf/bbl)", xaxt = "n", yaxt = "n",
       ylim = c(0, max(gor, na.rm = TRUE) * 1.05))
  grid_y()
  points(dt, gor, pch = 16, cex = .7, col = adjustcolor(COL["gas"], .7))
  s <- smooth_trend(as.numeric(dt), gor)
  if (!is.null(s)) lines(as.Date(s$x, origin = "1970-01-01"), s$y, col = TEXT, lwd = 2)
  axis.Date(1, dt); axis_y(digits = 1)
  leg("topleft", c("Monthly", "Spline trend"), col = c(COL["gas"], TEXT), pch = c(16, NA), lty = c(NA, 1), lwd = 2)
}

plot_days_on <- function(p, months = 36) {
  dark_par()
  p <- utils::tail(p, months)
  dt <- as.Date(p$date)
  full <- p$days_on >= DAYS - .01
  b <- barplot(p$days_on, col = ifelse(full, "#5f6b7c", "#fbb315"), border = NA, space = .25,
               ylim = c(0, 40), ylab = "Producing days", yaxt = "n")
  abline(h = DAYS, col = TEXT_2, lty = 3)
  axis(2, at = seq(0, 30, 10))
  lab <- seq(1, length(dt), by = 6)
  axis(1, at = b[lab], labels = format(dt[lab], "%b %y"), tick = FALSE)
  leg("topleft", c("Full month", "Downtime"), fill = c("#5f6b7c", "#fbb315"), border = NA, horiz = TRUE)
}

# ---- Portfolio ----------------------------------------------------------------

plot_type_curve <- function(tc, selected) {
  dark_par()
  cv <- tc$curves; b <- tc$bands[is.finite(tc$bands$p50), ]
  plot(cv$t, cv$q, log = "y", type = "n", xlab = "", ylab = "Rate / peak rate (log)",
       ylim = range(c(cv$q, b$p90), na.rm = TRUE), yaxt = "n")
  grid_y()
  for (id in unique(cv$well_id)) with(cv[cv$well_id == id, ], lines(t, q, col = adjustcolor(TEXT_2, .25), lwd = 1))
  polygon(c(b$t, rev(b$t)), c(b$p10, rev(b$p90)), col = adjustcolor(COL["oil"], .25), border = NA)
  lines(b$t, b$p50, col = COL["oil"], lwd = 3)
  if (selected %in% cv$well_id) with(cv[cv$well_id == selected, ], lines(t, q, col = "white", lwd = 2.5))
  axis(2, at = axTicks(2), labels = formatC(axTicks(2), format = "g"))
  mtext("Months since peak", side = 1, line = 2, col = TEXT_2, cex = .8)
  leg("topright", c("Individual wells", "P90 – P10 band", "P50 type curve", paste("Selected:", selected)),
      col = c(adjustcolor(TEXT_2, .5), NA, COL["oil"], "white"),
      fill = c(NA, adjustcolor(COL["oil"], .25), NA, NA), border = NA,
      lty = c(1, NA, 1, 1), lwd = c(1, NA, 3, 2.5))
}

plot_eur_bars <- function(pe, selected) {
  pe <- pe[order(pe$eur), ]
  n <- nrow(pe)
  dark_par(mar = c(3, 5.5, 1, 4.5))
  m <- rbind(pe$cum, pe$remaining) / 1e3
  b <- barplot(m, horiz = TRUE, names.arg = pe$well_id, border = "#2f343c",
               col = c(COL["oil"], adjustcolor(COL["oil"], .35)), xlab = "", xaxt = "n",
               xlim = c(0, max(colSums(m)) * 1.15), space = .3, cex.names = .8)
  axis(1, at = axTicks(1), labels = fmt(axTicks(1)))
  abline(v = axTicks(1), col = GRID, lwd = .5)
  text(colSums(m), b, fmt_vol(pe$eur), pos = 4, col = TEXT, cex = .75, xpd = TRUE)
  s <- which(pe$well_id == selected)
  if (length(s)) axis(2, at = b[s], labels = selected, font = 2, col.axis = "white", tick = FALSE, cex.axis = .8)
  mtext("EUR (Mbbl)", side = 1, line = 2, col = TEXT_2, cex = .8)
  leg("bottomright", c("Produced (cumulative)", "Remaining (forecast)"),
      fill = c(COL["oil"], adjustcolor(COL["oil"], .35)), border = NA)
}
