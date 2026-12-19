# ---------------------------------------------------------------------------
# Waterflood surveillance: simulated sector, CRM fit, forecast, advice
#
# This backs the "adaptive waterflood" console in the React app. Nothing
# here is an LLM: the "agent" is a set of rules over numbers R computes.
#
#   1. simulate_waterflood()  a sector with 4 injectors and 8 producers,
#                             18 months of daily data (simulated; the true
#                             connectivity is kept so tests can check the fit)
#   2. fit_crm()              capacitance-resistance model (CRMP) per
#                             producer: liquid rate = low-pass filter of the
#                             injection it receives, weighted by connectivity
#   3. fit_water_cut()        logistic water cut vs connected cum. injection
#   4. flood_forecast()       both models rolled forward for an injection plan
#   5. flood_recommendation() finds the producer heading for breakthrough,
#                             the injector feeding it, and tests injection cuts
#
# The fitted model is computed once per R process and cached, like the
# production data in data.R.
# ---------------------------------------------------------------------------

.flood <- new.env(parent = emptyenv())

# Run `expr` with a fixed seed without disturbing the caller's RNG stream.
with_seed <- function(seed, expr) {
  old <- get0(".Random.seed", envir = globalenv(), inherits = FALSE)
  on.exit(if (is.null(old)) rm(".Random.seed", envir = globalenv())
          else assign(".Random.seed", old, envir = globalenv()))
  set.seed(seed)
  expr
}

# Piecewise-constant setpoints (changed every ~6 weeks) with daily noise.
# The setpoint changes are what make connectivity identifiable: a producer
# "answers" the injectors whose changes it echoes.
injection_series <- function(n_days, base) {
  steps <- sort(sample(seq(30, n_days - 30), floor(n_days / 45)))
  level <- base * cumprod(c(1, exp(stats::rnorm(length(steps), 0, 0.09))))
  setpoint <- level[findInterval(seq_len(n_days), steps) + 1]
  setpoint * exp(stats::rnorm(n_days, 0, 0.025))
}

crm_filter <- function(u, tau, q_init) {
  a <- exp(-1 / tau)
  as.vector(stats::filter((1 - a) * u, a, method = "recursive", init = q_init))
}

water_cut_curve <- function(W, w0, W50, s, wmax = 0.95) {
  w0 + (wmax - w0) * stats::plogis((W - W50) / s)
}

#' Simulate a waterflood sector
#'
#' @param n_days Days of history.
#' @param as_of Last day of history.
#' @param seed Random seed (the caller's RNG stream is left untouched).
#' @return A list with well tables, daily injection (`inj_rate`, days x
#'   injectors), producer liquid rate, water cut, BHP, and the `truth`
#'   used to generate them.
#' @export
simulate_waterflood <- function(n_days = 540, as_of = Sys.Date(), seed = 2026) {
  with_seed(seed, {
    inj <- data.frame(
      well_id = sprintf("I-%02d", 11:14),
      x = c(640, 1380, 620, 1370), y = c(620, 640, 1390, 1360),
      stringsAsFactors = FALSE
    )
    px <- c(220, 1010, 1790, 200, 1810, 230, 1000, 1780)
    py <- c(210, 170, 230, 1010, 990, 1790, 1830, 1800)
    prod <- data.frame(
      well_id = sprintf("P-%02d", 1:8),
      x = round(px + stats::rnorm(8, 0, 25)), y = round(py + stats::rnorm(8, 0, 25)),
      stringsAsFactors = FALSE
    )
    ni <- nrow(inj); np <- nrow(prod)

    # True connectivity: decays with distance, perturbed by heterogeneity,
    # plus one high-permeability channel I-14 -> P-07.
    d <- sqrt(outer(inj$x, prod$x, "-")^2 + outer(inj$y, prod$y, "-")^2)
    f <- exp(-d / 500) * exp(matrix(stats::rnorm(ni * np, 0, 0.3), ni))
    f[4, 7] <- f[4, 7] * 3.5
    f <- f / rowSums(f) * 0.92            # 8% of injection leaves the sector
    dimnames(f) <- list(inj$well_id, prod$well_id)
    tau <- stats::setNames(round(stats::runif(np, 6, 22), 1), prod$well_id)

    base <- c(3600, 4000, 3300, 4200)
    I <- sapply(base, function(b) injection_series(n_days, b))
    I[150:153, 1] <- 0                    # two short shutdowns
    I[n_days - 40 + 0:2, 3] <- 0
    colnames(I) <- inj$well_id

    U <- I %*% f                          # injection support, days x producers
    q <- sapply(seq_len(np), function(j) crm_filter(U[, j], tau[j], U[1, j]))

    # Water cut: logistic in cumulative connected injection W, scaled by the
    # volume each producer received in the window. Each producer is given a
    # present water cut and a spread (wide = slow rise); P-07, on the
    # channel, rises fast.
    W <- apply(U, 2, cumsum)
    W_end <- W[n_days, ]
    wc_now <- c(0.72, 0.68, 0.58, 0.70, 0.64, 0.69, 0.55, 0.62)
    spread <- c(1.00, 1.10, 0.90, 1.20, 1.00, 1.10, 0.20, 0.95)
    w0 <- stats::runif(np, 0.08, 0.20)
    mid <- 1 - spread * stats::qlogis((wc_now - w0) / (0.95 - w0))
    wc <- sapply(seq_len(np), function(j)
      water_cut_curve(W[, j], w0[j], mid[j] * W_end[j], spread[j] * W_end[j]))

    q_obs <- q * exp(matrix(stats::rnorm(n_days * np, 0, 0.025), n_days))
    wc_obs <- wc + matrix(stats::rnorm(n_days * np, 0, 0.008), n_days)
    wc_obs[] <- pmin(0.97, pmax(0.01, wc_obs))
    bhp <- 3380 - 0.30 * q + matrix(stats::rnorm(n_days * np, 0, 20), n_days)
    colnames(q_obs) <- colnames(wc_obs) <- colnames(bhp) <- prod$well_id

    list(
      dates = seq(as_of - n_days + 1, as_of, by = "day"),
      injectors = inj, producers = prod,
      inj_rate = round(I), liquid_rate = round(q_obs, 1),
      water_cut = round(wc_obs, 4), bhp = round(bhp),
      truth = list(f = f, tau = tau, w0 = w0, mid = mid, spread = spread)
    )
  })
}

#' Fit a capacitance-resistance model (CRMP) to one producer
#'
#' Liquid rate is modelled as \eqn{q_t = a q_{t-1} + (1 - a) \sum_i f_i I_{i,t}}
#' with \eqn{a = e^{-1/\tau}}: injection arrives filtered by a time
#' constant `tau` (days), weighted by connectivities `f` in \[0, 1\].
#'
#' @param inj_rate Matrix of injection rates, days x injectors.
#' @param q Observed liquid rate of the producer.
#' @return List with `f`, `tau`, `fitted` and `r_squared`.
#' @export
fit_crm <- function(inj_rate, q) {
  ni <- ncol(inj_rate)
  scale <- stats::var(q)
  sse <- function(p) {
    pred <- crm_filter(as.vector(inj_rate %*% p[1:ni]), exp(p[ni + 1]), q[1])
    sum((pred - q)^2) / scale
  }
  opt <- stats::optim(c(rep(0.2, ni), log(10)), sse, method = "L-BFGS-B",
                      lower = c(rep(0, ni), log(1)), upper = c(rep(1, ni), log(120)))
  f <- stats::setNames(opt$par[1:ni], colnames(inj_rate))
  tau <- exp(opt$par[ni + 1])
  fitted <- crm_filter(as.vector(inj_rate %*% f), tau, q[1])
  list(f = f, tau = tau, fitted = fitted,
       r_squared = 1 - sum((q - fitted)^2) / sum((q - mean(q))^2))
}

#' Fit a logistic water cut curve against cumulative connected injection
#'
#' @param W Cumulative connected injection (bbl).
#' @param wc Observed water cut (fraction).
#' @param wmax Ultimate water cut (fixed).
#' @return List with `w0`, `W50`, `s`, `fitted`, `r_squared`.
#' @export
fit_water_cut <- function(W, wc, wmax = 0.95) {
  Wn <- W / max(W)
  sse <- function(p) sum((water_cut_curve(Wn, p[1], p[2], p[3], wmax) - wc)^2)
  opt <- stats::optim(c(0.1, 1, 0.3), sse, method = "L-BFGS-B",
                      lower = c(0, -3, 0.03), upper = c(0.6, 4, 3))
  fitted <- water_cut_curve(Wn, opt$par[1], opt$par[2], opt$par[3], wmax)
  list(w0 = opt$par[1], W50 = opt$par[2] * max(W), s = opt$par[3] * max(W), wmax = wmax,
       fitted = fitted, r_squared = 1 - sum((wc - fitted)^2) / sum((wc - mean(wc))^2))
}

# Simulated data + fitted models, cached per R process.
flood_model <- function() {
  if (!is.null(.flood$model)) return(.flood$model)
  sim <- simulate_waterflood()
  I <- sim$inj_rate
  fits <- lapply(sim$producers$well_id, function(p) {
    crm <- fit_crm(I, sim$liquid_rate[, p])
    W <- cumsum(as.vector(I %*% crm$f))
    list(crm = crm, wc = fit_water_cut(W, sim$water_cut[, p]), W_end = W[length(W)])
  })
  names(fits) <- sim$producers$well_id
  .flood$model <- list(sim = sim, fits = fits)
  .flood$model
}

#' Roll the fitted models forward for an injection plan
#'
#' @param plan Matrix horizon_days x injectors of future injection rates.
#' @param model Output of the internal `flood_model()`.
#' @return List of matrices (days x producers): `liquid`, `water_cut`,
#'   `oil`, `water`.
#' @export
flood_forecast <- function(plan, model = flood_model()) {
  out <- lapply(model$fits, function(ft) {
    u <- as.vector(plan %*% ft$crm$f)
    q <- crm_filter(u, ft$crm$tau, utils::tail(ft$crm$fitted, 1))
    W <- ft$W_end + cumsum(u)
    wc <- water_cut_curve(W, ft$wc$w0, ft$wc$W50, ft$wc$s, ft$wc$wmax)
    cbind(q = q, wc = wc)
  })
  liquid <- sapply(out, function(m) m[, "q"])
  wc <- sapply(out, function(m) m[, "wc"])
  list(liquid = liquid, water_cut = wc, oil = liquid * (1 - wc), water = liquid * wc)
}

# Current injection (mean of the last 30 days, ignoring shutdown days)
# held constant over the horizon. Optionally one injector is cut and the
# volume it loses goes to the other injectors, so total
# injection (voidage replacement) is unchanged. The moved volume is shared in
# proportion to the receiving injectors' rates (same % increase for each).
injection_plan <- function(horizon, cut_well = NULL, cut = 0, model = flood_model()) {
  recent <- utils::tail(model$sim$inj_rate, 30)
  rate <- apply(recent, 2, function(x) mean(x[x > 0]))
  if (!is.null(cut_well) && cut > 0) {
    moved <- rate[cut_well] * cut
    others <- setdiff(names(rate), cut_well)
    rate[cut_well] <- rate[cut_well] - moved
    rate[others] <- rate[others] * (1 + moved / sum(rate[others]))
  }
  matrix(rate, horizon, length(rate), byrow = TRUE, dimnames = list(NULL, names(rate)))
}

first_crossing <- function(x, threshold) {
  i <- which(x >= threshold)
  if (length(i)) i[1] else NA_integer_
}

#' Find the producer at risk of water breakthrough and test injection shifts
#'
#' The producer forecast to cross `threshold` first is the target; the
#' injector with the highest fitted connectivity to it is the lever. Each
#' candidate moves a share of that injector's volume to the other
#' injectors (total injection unchanged) and is scored on breakthrough
#' deferral, sector oil and produced water. The pick is the largest
#' deferral that loses no more than 0.5% of sector oil and raises no
#' injector by more than `max_increase` (a stand-in for facility limits).
#'
#' @param horizon_days Forecast horizon.
#' @param threshold Water cut treated as "breakthrough" (fraction).
#' @param cuts Candidate reductions of the lever injector (fractions).
#' @param max_increase Largest allowed increase on a receiving injector.
#' @param min_lead_days Producers crossing sooner than this are left out
#'   (too late for an injection change to matter).
#' @return A list describing the recommendation, or `type = "none"`.
#' @export
flood_recommendation <- function(horizon_days = 180, threshold = 0.8,
                                 cuts = c(0.10, 0.20, 0.30, 0.40), max_increase = 0.25,
                                 min_lead_days = 14) {
  m <- flood_model()
  base_plan <- injection_plan(horizon_days)
  base <- flood_forecast(base_plan)
  wc_now <- sapply(m$fits, function(ft) utils::tail(ft$wc$fitted, 1))
  cross <- apply(base$water_cut, 2, first_crossing, threshold = threshold)
  at_risk <- names(cross)[wc_now < threshold & !is.na(cross) & cross >= min_lead_days]
  if (!length(at_risk)) {
    return(list(type = "none", horizon_days = horizon_days, threshold = threshold,
                baseline = base,
                text = sprintf("No producer is forecast to cross %d%% water cut within %d days.",
                               round(100 * threshold), horizon_days)))
  }
  producer <- at_risk[which.min(cross[at_risk])]
  f <- m$fits[[producer]]$crm$f
  injector <- names(which.max(f))

  sector_oil <- sum(base$oil)
  options <- lapply(cuts, function(cut) {
    plan <- injection_plan(horizon_days, injector, cut)
    fc <- flood_forecast(plan)
    c_new <- first_crossing(fc$water_cut[, producer], threshold)
    others <- setdiff(colnames(plan), injector)
    list(cut_pct = round(100 * cut),
         moved_bwpd = base_plan[1, injector] * cut,
         max_increase_pct = 100 * max(plan[1, others] / base_plan[1, others] - 1),
         crossing_day = c_new,
         deferral_days = if (is.na(c_new)) horizon_days - cross[[producer]] else c_new - cross[[producer]],
         deferral_open = is.na(c_new),        # TRUE: no crossing within the horizon
         oil_delta_bopd = (sum(fc$oil) - sector_oil) / horizon_days,
         oil_delta_pct = 100 * (sum(fc$oil) - sector_oil) / sector_oil,
         water_delta_bwpd = (sum(fc$water) - sum(base$water)) / horizon_days,
         forecast = fc)
  })
  feasible <- vapply(options, function(o)
    o$oil_delta_pct >= -0.5 && o$max_increase_pct <= 100 * max_increase, logical(1))
  for (k in seq_along(options)) options[[k]]$feasible <- feasible[k]
  pick <- if (any(feasible)) {
    which(feasible)[which.max(vapply(options[feasible], `[[`, 0, "deferral_days"))]
  } else 1L
  best <- options[[pick]]

  list(type = "shift_injection", producer = producer, injector = injector,
       receivers = setdiff(colnames(base_plan), injector),
       horizon_days = horizon_days, threshold = threshold,
       max_increase_pct = 100 * max_increase,
       connectivity = f[[injector]], share = f[[injector]] / sum(f),
       tau = m$fits[[producer]]$crm$tau,
       crm_r2 = m$fits[[producer]]$crm$r_squared, wc_r2 = m$fits[[producer]]$wc$r_squared,
       wc_now = wc_now[[producer]],
       wc_slope_30d = wc_slope(m$sim$water_cut[, producer]),
       baseline_crossing_day = cross[[producer]],
       any_feasible = any(feasible),
       best = best[names(best) != "forecast"], forecast = best$forecast, baseline = base,
       options = lapply(options, function(o) o[names(o) != "forecast"]))
}

# Water cut change over the last 30 days, in percentage points (from a
# linear fit, so daily noise does not dominate).
wc_slope <- function(wc) {
  y <- utils::tail(wc, 30)
  100 * 29 * unname(stats::coef(stats::lm(y ~ seq_along(y)))[2])
}
