# ---------------------------------------------------------------------------
# Analysis functions used by the API.
#
# Each function takes plain arguments and returns plain R objects (data
# frames / lists). They know nothing about HTTP, which keeps them easy to
# unit test and reusable from Shiny, Quarto reports or scripts.
# ---------------------------------------------------------------------------

#' Production history of one well
#'
#' @param well_id Well identifier, e.g. `"ER-01"`.
#' @return Data frame of monthly production, or `NULL` if the well is unknown.
#' @export
well_production <- function(well_id) {
  prod <- production_data()
  out <- prod[prod$well_id == well_id, , drop = FALSE]
  if (nrow(out) == 0) return(NULL)
  rownames(out) <- NULL
  out
}

#' One row per well with current rates and cumulative volumes
#'
#' @param field Optional field name to filter on.
#' @export
well_summary <- function(field = NULL) {
  w <- wells()
  if (!is.null(field) && nzchar(field)) w <- w[w$field == field, , drop = FALSE]
  prod <- production_data()

  rows <- lapply(w$well_id, function(id) {
    p <- prod[prod$well_id == id, ]
    last <- p[nrow(p), ]
    data.frame(
      well_id = id,
      months_on = nrow(p),
      cum_oil_bbl = sum(p$oil_bbl),
      cum_gas_mcf = sum(p$gas_mcf),
      cum_water_bbl = sum(p$water_bbl),
      peak_oil_rate = max(p$oil_rate),
      last_oil_rate = last$oil_rate,
      last_days_on = last$days_on,
      status = well_status(last$days_on, last$oil_rate),
      last_gas_rate = last$gas_rate,
      last_water_rate = last$water_rate,
      last_water_cut_pct = round(100 * last$water_bbl / max(1, last$water_bbl + last$oil_bbl), 1),
      last_gor = round(last$gas_mcf / max(1, last$oil_bbl), 2),
      stringsAsFactors = FALSE
    )
  })
  out <- merge(w, do.call(rbind, rows), by = "well_id")
  out[order(out$well_id), , drop = FALSE]
}

# Operating status from the latest month. Thresholds are business rules,
# so they live in R (one place), not in the frontend.
well_status <- function(days_on, oil_rate, low_rate = 25) {
  if (days_on == 0) "Shut-in" else if (oil_rate < low_rate) "Low rate" else "Producing"
}

#' Field-level totals
#' @export
field_summary <- function() {
  s <- well_summary()
  agg <- lapply(split(s, s$field), function(d) {
    data.frame(
      field = d$field[1],
      wells = nrow(d),
      producing = sum(d$status != "Shut-in"),
      oil_rate = round(sum(d$last_oil_rate)),
      gas_rate = round(sum(d$last_gas_rate)),
      cum_oil_bbl = sum(d$cum_oil_bbl),
      cum_gas_mcf = sum(d$cum_gas_mcf),
      cum_water_bbl = sum(d$cum_water_bbl),
      stringsAsFactors = FALSE
    )
  })
  out <- do.call(rbind, agg)
  rownames(out) <- NULL
  out
}

#' Monthly production summed over wells (optionally one field)
#' @noRd
field_production <- function(field = NULL) {
  prod <- production_data()
  if (!is.null(field) && nzchar(field)) {
    ids <- wells()$well_id[wells()$field == field]
    prod <- prod[prod$well_id %in% ids, ]
  }
  agg <- stats::aggregate(
    cbind(oil_bbl, gas_mcf, water_bbl) ~ date,
    data = prod, FUN = sum
  )
  agg$active_wells <- as.vector(table(prod$date[prod$days_on > 0])[agg$date])
  agg$active_wells[is.na(agg$active_wells)] <- 0L
  agg[order(agg$date), ]
}

#' Decline analysis for one well: fit, forecast, EUR
#'
#' The fit starts at the peak month (standard practice: ramp-up months
#' are not part of the decline).
#' @noRd
well_decline <- function(well_id, model = "hyperbolic", forecast_months = 120, econ_limit = 5) {
  p <- well_production(well_id)
  if (is.null(p)) return(NULL)

  peak <- which.max(p$oil_rate)
  hist <- p[peak:nrow(p), ]
  t <- hist$month - hist$month[1]
  fit <- fit_decline(t, hist$oil_rate, model = model)

  # Fitted curve over the history, then the forecast beyond it
  fitted <- data.frame(
    month = hist$month,
    fitted_rate = arps_rate(t, fit$qi, fit$di, fit$b)
  )
  fc <- forecast_decline(fit, t_start = max(t) + 1, months = forecast_months, econ_limit = econ_limit)
  fc$month <- fc$month + hist$month[1]

  last_date <- as.Date(p$date[nrow(p)])
  fc$date <- if (nrow(fc)) format(seq(last_date, by = "month", length.out = nrow(fc) + 1)[-1]) else character()

  cum_oil <- sum(p$oil_bbl)
  remaining <- sum(fc$volume)

  list(
    well_id = well_id,
    params = fit,
    cum_oil_bbl = cum_oil,
    remaining_bbl = round(remaining),
    eur_bbl = round(cum_oil + remaining),
    forecast_end = if (nrow(fc)) fc$date[nrow(fc)] else NA_character_,
    history = merge(p[, c("date", "month", "oil_rate")], fitted, by = "month", all.x = TRUE),
    forecast = fc[, c("date", "month", "rate")]
  )
}
