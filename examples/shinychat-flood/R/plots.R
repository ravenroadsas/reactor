# Base-R plots on a transparent background, styled for the glass cards.
# One unit per y axis; a legend whenever there is more than one series.

glass_par <- function(mar = c(2.6, 4.2, 1, 1)) {
  par(bg = NA, fg = "#5f6b80", col.axis = COL$text2, col.lab = COL$text2, mar = mar,
      mgp = c(3, .6, 0), las = 1, cex.axis = .85, tcl = -.25, family = "sans")
}
grid_y <- function() abline(h = axTicks(2), col = COL$grid, lwd = .7)
axis_y <- function(digits = 0) axis(2, at = axTicks(2), labels = fmt(axTicks(2), digits), col = NA)
leg <- function(pos, labels, ..., cex = .8) legend(pos, labels, bty = "n", text.col = COL$text, cex = cex, ...)
axis_dates <- function(d) {
  at <- seq(as.Date(format(min(d), "%Y-%m-01")), max(d), by = "2 months")
  axis(1, at = at, labels = format(at, "%b %y"), col = NA)
}

plot_sector_map <- function(ov, type = "all") {
  glass_par(mar = c(.5, .5, .5, .5))
  S <- ov$map$size
  plot(NA, xlim = c(-60, S + 60), ylim = c(-260, S + 60), asp = 1, axes = FALSE, xlab = "", ylab = "")
  rect(0, 0, S, S, col = "#0a1428aa", border = "#ffffff18")
  lv <- ov$map$levels
  for (c in ov$map$contours) {
    t <- (c$level - min(lv)) / diff(range(lv))
    lines(c$points[, 1], c$points[, 2], col = adjustcolor(COL$contour, .15 + .45 * t),
          lwd = if (c$level %% 400 == 0) 1.4 else .8)
  }
  inj <- ov$injectors; prod <- ov$producers; cx <- ov$connectivity; rec <- ov$recommendation
  if (type == "all") for (r in seq_along(cx$injectors)) for (k in seq_along(cx$producers)) {
    f <- cx$matrix[r, k]
    if (f < 0.12) next
    a <- inj[inj$well_id == cx$injectors[r], ]; b <- prod[prod$well_id == cx$producers[k], ]
    hot <- identical(rec$injector, a$well_id) && identical(rec$producer, b$well_id)
    segments(a$x, a$y, b$x, b$y, col = if (hot) COL$action else adjustcolor(COL$injector, .35),
             lwd = 1 + 10 * f, lty = if (hot) 2 else 1)
  }
  ring <- function(w) points(w$x[w$status != "Active"], w$y[w$status != "Active"], cex = 3.6, col = COL$action, lwd = 2)
  if (type != "producer") {
    points(inj$x, inj$y, pch = 24, cex = 2.1, bg = COL$injector, col = "#ffffffaa", lwd = 1.2)
    ring(inj)
    text(inj$x, inj$y - 95, inj$well_id, col = COL$text, cex = .85, font = 2)
  }
  if (type != "injector") {
    points(prod$x, prod$y, pch = 21, cex = 2.1, bg = COL$producer, col = "#ffffffaa", lwd = 1.2)
    ring(prod)
    text(prod$x, prod$y - 95, prod$well_id, col = COL$text, cex = .85, font = 2)
  }
  leg("bottom", c("Injector", "Producer", "Connectivity > 0.12", "Recommended change", "Watch / pending"),
      pch = c(24, 21, NA, NA, 1), pt.bg = c(COL$injector, COL$producer, NA, NA, NA), pt.cex = c(1.2, 1.2, NA, NA, 1.6),
      col = c("#ffffffaa", "#ffffffaa", adjustcolor(COL$injector, .5), COL$action, COL$action),
      lty = c(NA, NA, 1, 2, NA), lwd = c(NA, NA, 3, 2, 1.5), ncol = 3, cex = .75, inset = c(0, 0.01))
}

plot_trend <- function(ov) {
  h <- ov$trend$history; f <- ov$trend$forecast
  hd <- as.Date(h$date); fd <- c(max(hd), as.Date(f$date))
  has_plan <- "oil_plan" %in% names(f)
  xl <- range(c(hd, fd))
  op <- par(mfrow = c(2, 1)); on.exit(par(op))
  panel <- function(y, base, plan, col, lab, digits) {
    glass_par(mar = c(if (lab == "Water cut (%)") 2.4 else .6, 4.2, .6, 1))
    yl <- range(c(y, base, if (has_plan) plan), na.rm = TRUE)
    plot(NA, xlim = xl, ylim = yl, axes = FALSE, xlab = "", ylab = lab)
    grid_y(); axis_y(digits)
    if (lab == "Water cut (%)") axis_dates(c(hd, fd))
    abline(v = max(hd), col = "#ffffff55", lty = 3)
    lines(hd, y, col = col, lwd = 1.3)
    lines(fd, c(tail(y, 1), base), col = COL$baseline, lty = 2, lwd = 1.5)
    if (has_plan) lines(fd, c(tail(y, 1), plan), col = COL$plan, lty = 2, lwd = 1.7)
  }
  panel(h$oil, f$oil_base, f$oil_plan, COL$oil, "Oil rate (bopd)", 0)
  leg("topright", c("Observed", "Do nothing", if (has_plan) "Recommended plan"),
      col = c(COL$oil, COL$baseline, if (has_plan) COL$plan), lty = c(1, 2, 2), lwd = 2, horiz = TRUE)
  panel(h$wc, f$wc_base, f$wc_plan, COL$water, "Water cut (%)", 0)
}

# Drawn into the chat as an image (htmltools::plotTag).
plot_breakthrough <- function(ov) {
  t <- ov$target; rec <- ov$recommendation; thr <- rec$threshold_pct
  hd <- as.Date(t$history$date); fd <- c(max(hd), as.Date(t$forecast$date))
  last <- tail(t$history$fitted, 1)
  base <- c(last, t$forecast$baseline); plan <- c(last, t$forecast$plan)
  glass_par(mar = c(2.4, 4, .8, 1))
  ymin <- max(0, floor((min(t$history$fitted) - 5) / 20) * 20)
  plot(NA, xlim = range(c(hd, fd)), ylim = c(ymin, 100), axes = FALSE, xlab = "", ylab = "Water cut (%)")
  grid_y(); axis_y(); axis_dates(c(hd, fd))
  polygon(c(fd, rev(fd)), c(plan, rev(base)), col = adjustcolor(COL$plan, .3), border = NA)
  abline(h = thr, col = COL$action, lty = 2)
  text(min(hd), thr + 3, sprintf("%d%% breakthrough", thr), adj = 0, col = COL$action, cex = .75)
  abline(v = max(hd), col = "#ffffff55", lty = 3)
  lines(hd, t$history$observed, col = adjustcolor(COL$water, .5), lwd = .8)
  lines(hd, t$history$fitted, col = COL$water, lwd = 2)
  lines(fd, base, col = COL$baseline, lty = 2, lwd = 2)
  lines(fd, plan, col = COL$plan, lwd = 2.4)
  xb <- fd[which(base >= thr)[1]]; xp <- fd[which(plan >= thr)[1]]
  if (!is.na(xb)) points(xb, thr, pch = 21, bg = COL$baseline, col = "#0b1020", cex = 1.3)
  if (!is.na(xp)) points(xp, thr, pch = 21, bg = COL$plan, col = "#0b1020", cex = 1.5)
  leg("bottomright", c("Observed / fitted", "Do nothing", "Recommended plan",
                       sprintf("Crossing deferred %s%d days", if (rec$deferral_open) "\u2265 " else "", rec$deferral_days)),
      col = c(COL$water, COL$baseline, COL$plan, NA), lty = c(1, 2, 1, NA), lwd = 2)
}
