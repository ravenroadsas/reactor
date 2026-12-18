# Data preparation on top of the wellprod package. Everything here is plain
# R and would be identical behind a plumber API.

DAYS <- 30.4375

# Field-level monthly series in daily units, for KPI cards and sparklines
field_series <- function(field = "") {
  d <- wellprod:::field_production(field)
  data.frame(
    date = as.Date(d$date),
    oil_rate = d$oil_bbl / DAYS,
    gas_rate = d$gas_mcf / DAYS,
    water_rate = d$water_bbl / DAYS,
    water_cut = 100 * d$water_bbl / pmax(1, d$water_bbl + d$oil_bbl),
    gor = d$gas_mcf / pmax(1, d$oil_bbl),
    active_wells = d$active_wells
  )
}

# Monthly oil volume per field (for the stacked area chart)
oil_by_field <- function(field = "") {
  p <- production_data()
  w <- wells()
  p$field <- w$field[match(p$well_id, w$well_id)]
  if (nzchar(field)) p <- p[p$field == field, ]
  m <- tapply(p$oil_bbl / DAYS, list(p$date, p$field), sum)
  m[is.na(m)] <- 0
  list(date = as.Date(rownames(m)), rates = m)
}

# Decline fit + EUR for every well in a field (Portfolio view).
# ~10 ms per well: fine for this demo; for 1000s of wells precompute in a
# scheduled job instead (see README "Performance at scale").
portfolio_eur <- function(well_ids, model, forecast_months, econ_limit) {
  rows <- lapply(well_ids, function(id) {
    d <- tryCatch(
      wellprod:::well_decline(id, model = model, forecast_months = forecast_months, econ_limit = econ_limit),
      error = function(e) NULL
    )
    if (is.null(d)) return(NULL)
    data.frame(well_id = id, cum = d$cum_oil_bbl, remaining = d$remaining_bbl, eur = d$eur_bbl,
               b = d$params$b, di = d$params$di_annual_pct, r2 = d$params$r_squared)
  })
  do.call(rbind, rows)
}

# Normalised rate-vs-time curves from each well's peak, plus P10/P50/P90
type_curve <- function(well_ids, max_months = 60) {
  curves <- lapply(well_ids, function(id) {
    p <- well_production(id)
    k <- which.max(p$oil_rate)
    q <- p$oil_rate[k:nrow(p)]
    q <- q[seq_len(min(length(q), max_months + 1))]
    data.frame(well_id = id, t = seq_along(q) - 1, q = q / q[1])
  })
  all <- do.call(rbind, curves)
  all <- all[all$q > 0, ]
  qs <- do.call(rbind, lapply(split(all$q, all$t), function(v) {
    if (length(v) < 3) return(c(p10 = NA, p50 = NA, p90 = NA, n = length(v)))
    # Reserves convention: P90 = low case, P10 = high case
    c(p10 = unname(quantile(v, .9)), p50 = median(v), p90 = unname(quantile(v, .1)), n = length(v))
  }))
  list(curves = all, bands = data.frame(t = as.numeric(rownames(qs)), qs))
}
