# ---------------------------------------------------------------------------
# Arps decline curve analysis
#
# Pure R, no Shiny / no API code: this is the kind of logic that already
# lives in your packages today, and it does not change when the UI moves
# from Shiny to React.
#
#   q(t) = qi / (1 + b * Di * t)^(1/b)     hyperbolic (0 < b < 2)
#   q(t) = qi * exp(-Di * t)               exponential (b = 0)
#   q(t) = qi / (1 + Di * t)               harmonic    (b = 1)
#
# t is in months, qi in bbl/d, Di is the nominal monthly decline rate.
# ---------------------------------------------------------------------------

#' Arps decline rate
#'
#' @param t Time since start of decline, in months.
#' @param qi Initial rate.
#' @param di Nominal decline rate per month.
#' @param b Arps b-factor. `0` gives exponential decline.
#' @return Rate at each `t`.
#' @export
#' @examples
#' arps_rate(0:12, qi = 800, di = 0.12, b = 0.9)
arps_rate <- function(t, qi, di, b) {
  if (b < 1e-6) {
    qi * exp(-di * t)
  } else {
    qi / (1 + b * di * t)^(1 / b)
  }
}

#' Fit an Arps decline curve
#'
#' Fits by least squares on log(rate), which weights early and late
#' production evenly. Months with zero rate (shut-in) are ignored.
#'
#' @param t Months since start of decline.
#' @param q Observed rates.
#' @param model One of `"hyperbolic"`, `"exponential"`, `"harmonic"`.
#' @return A list with `model`, `qi`, `di`, `b`, `di_annual_pct`
#'   (effective annual decline in the first year) and `r_squared`.
#' @export
fit_decline <- function(t, q, model = c("hyperbolic", "exponential", "harmonic")) {
  model <- match.arg(model)
  keep <- is.finite(q) & q > 0
  t <- t[keep]
  q <- q[keep]
  if (length(q) < 4) stop("Need at least 4 producing months to fit a decline.")

  fixed_b <- switch(model, exponential = 0, harmonic = 1, hyperbolic = NA)

  # Parameters: log(qi), di, b (b only when free)
  sse <- function(p) {
    b <- if (is.na(fixed_b)) p[3] else fixed_b
    pred <- arps_rate(t, exp(p[1]), p[2], b)
    sum((log(q) - log(pred))^2)
  }
  start <- c(log(max(q[seq_len(min(3, length(q)))])), 0.1)
  lower <- c(log(1e-3), 1e-4)
  upper <- c(log(1e6), 2)
  if (is.na(fixed_b)) {
    start <- c(start, 0.8)
    lower <- c(lower, 0.01)
    upper <- c(upper, 2)
  }
  opt <- stats::optim(start, sse, method = "L-BFGS-B", lower = lower, upper = upper)

  qi <- exp(opt$par[1])
  di <- opt$par[2]
  b <- if (is.na(fixed_b)) opt$par[3] else fixed_b
  ss_tot <- sum((log(q) - mean(log(q)))^2)

  list(
    model = model,
    qi = qi,
    di = di,
    b = b,
    di_annual_pct = 100 * (1 - arps_rate(12, qi, di, b) / qi),
    r_squared = if (ss_tot > 0) 1 - opt$value / ss_tot else NA_real_
  )
}

#' Forecast production from a fitted decline
#'
#' @param fit Result of [fit_decline()].
#' @param t_start First forecast month (on the fit's time axis).
#' @param months Maximum forecast horizon, in months.
#' @param econ_limit Economic limit rate (bbl/d); forecast stops below it.
#' @return A data frame with `month`, `rate` (bbl/d) and `volume` (bbl).
#' @export
forecast_decline <- function(fit, t_start, months = 120, econ_limit = 5) {
  t <- t_start + seq_len(months) - 1
  rate <- arps_rate(t, fit$qi, fit$di, fit$b)
  keep <- rate >= econ_limit
  t <- t[keep]
  rate <- rate[keep]
  data.frame(month = t, rate = rate, volume = rate * DAYS_PER_MONTH)
}
