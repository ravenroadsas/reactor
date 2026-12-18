# ---------------------------------------------------------------------------
# Demo data
#
# In a real project this file would read from your production database
# (e.g. DBI + odbc against a data warehouse). Here we simulate a small,
# realistic dataset so the demo runs anywhere with no credentials.
#
# Everything is deterministic (fixed seed) and cached in a package-level
# environment, so every API call sees the same data.
# ---------------------------------------------------------------------------

.cache <- new.env(parent = emptyenv())

DAYS_PER_MONTH <- 30.4375

#' Well header data
#'
#' One row per well: identifier, field, completion type and location.
#'
#' @return A data frame.
#' @export
wells <- function() {
  ensure_data()
  .cache$wells
}

#' Monthly production volumes for all wells
#'
#' @return A data frame with one row per well and month: oil (bbl),
#'   gas (mcf), water (bbl) volumes, producing days and daily rates.
#' @export
production_data <- function() {
  ensure_data()
  .cache$production
}

ensure_data <- function() {
  if (is.null(.cache$production)) {
    # Scale is configurable for load testing, e.g. on Connect set the
    # environment variables WELLPROD_N_WELLS=1000, WELLPROD_START=1996-01-01
    sim <- simulate_production(
      n_wells = as.integer(Sys.getenv("WELLPROD_N_WELLS", "14")),
      start = as.Date(Sys.getenv("WELLPROD_START", "2021-01-01")),
      last_first_prod = as.Date(Sys.getenv("WELLPROD_LAST_FIRST_PROD", "2024-06-01"))
    )
    .cache$wells <- sim$wells
    .cache$production <- sim$production
    build_indexes()
  }
  invisible(TRUE)
}

simulate_production <- function(n_wells = 14, start = as.Date("2021-01-01"),
                                last_first_prod = as.Date("2024-06-01"),
                                seed = 42, as_of = as.Date("2026-11-01")) {
  set.seed(seed)

  fields <- data.frame(
    field = c("Eagle Ridge", "Red Mesa", "Sandstone Flats"),
    lat   = c(31.90, 32.35, 31.55),
    lon   = c(-102.30, -103.10, -101.80),
    # field "quality" scales initial rates
    quality = c(1.15, 0.85, 1.00),
    stringsAsFactors = FALSE
  )

  n_per_field <- if (n_wells == 14) c(5, 4, 5) else
    diff(round(seq(0, n_wells, length.out = 4)))
  id_fmt <- if (n_wells > 99) "%03d" else "%02d"
  first_dates <- seq(start, max(start, last_first_prod), by = "month")
  well_rows <- list()
  prod_rows <- list()

  for (f in seq_len(nrow(fields))) {
    for (i in seq_len(n_per_field[f])) {
      prefix <- toupper(substr(strsplit(fields$field[f], " ")[[1]], 1, 1))
      well_id <- sprintf(paste0("%s-", id_fmt), paste(prefix, collapse = ""), i)
      horizontal <- stats::runif(1) < 0.75
      lateral <- if (horizontal) round(stats::runif(1, 5000, 10500), -2) else NA
      first_prod <- first_dates[sample.int(length(first_dates), 1)]

      # "True" Arps parameters for this well (rates in bbl/d, time in months)
      qi <- fields$quality[f] * (if (horizontal) stats::runif(1, 550, 1100) else stats::runif(1, 180, 380))
      di <- stats::runif(1, 0.08, 0.20)  # nominal monthly decline
      b  <- stats::runif(1, 0.5, 1.3)
      gor0 <- stats::runif(1, 1.2, 2.8)  # mcf/bbl, rises over time
      wc0  <- stats::runif(1, 0.15, 0.45) # initial water cut

      months <- seq(first_prod, as_of, by = "month")
      t <- seq_along(months) - 1

      # 1-2 ramp-up months before peak, then Arps decline with noise
      oil_rate <- arps_rate(t, qi, di, b) * exp(stats::rnorm(length(t), 0, 0.07))
      oil_rate[1] <- oil_rate[1] * 0.55

      # Downtime: some months have fewer producing days, a few are shut-in
      days_on <- rep(DAYS_PER_MONTH, length(t))
      down <- stats::runif(length(t)) < 0.12
      days_on[down] <- round(stats::runif(sum(down), 8, 26))
      shut_in <- stats::runif(length(t)) < 0.02 & t > 2
      days_on[shut_in] <- 0

      # Month-to-month scatter on GOR and water cut. Drawn from a separate
      # random stream so the main sequence (and so every oil volume) is
      # unchanged by it.
      noise <- side_noise(length(t), key = seed * 1000 + f * 100 + i)
      gor <- gor0 * (1 + 0.025 * t) * exp(0.08 * noise[, 1])
      water_cut <- pmin(0.95, pmax(0.01, wc0 + 0.006 * t + 0.025 * noise[, 2]))
      water_rate <- oil_rate * water_cut / (1 - water_cut)

      well_rows[[length(well_rows) + 1]] <- data.frame(
        well_id = well_id,
        well_name = paste(fields$field[f], sprintf(id_fmt, i)),
        field = fields$field[f],
        type = if (horizontal) "Horizontal" else "Vertical",
        lateral_ft = lateral,
        first_prod = format(first_prod),
        lat = round(fields$lat[f] + stats::rnorm(1, 0, 0.05), 4),
        lon = round(fields$lon[f] + stats::rnorm(1, 0, 0.05), 4),
        stringsAsFactors = FALSE
      )

      prod_rows[[length(prod_rows) + 1]] <- data.frame(
        well_id = well_id,
        date = format(months),
        month = t,
        days_on = days_on,
        oil_bbl = round(oil_rate * days_on),
        gas_mcf = round(oil_rate * gor * days_on),
        water_bbl = round(water_rate * days_on),
        stringsAsFactors = FALSE
      )
    }
  }

  production <- do.call(rbind, prod_rows)
  # Calendar-day rates are what engineers plot; guard against shut-in months
  production$oil_rate <- ifelse(production$days_on > 0, round(production$oil_bbl / production$days_on, 1), 0)
  production$gas_rate <- ifelse(production$days_on > 0, round(production$gas_mcf / production$days_on, 1), 0)
  production$water_rate <- ifelse(production$days_on > 0, round(production$water_bbl / production$days_on, 1), 0)

  list(wells = do.call(rbind, well_rows), production = production)
}

# Two columns of standard-normal noise from their own seed, leaving the
# caller's random-number stream exactly where it was.
side_noise <- function(n, key) {
  old <- get0(".Random.seed", envir = globalenv(), inherits = FALSE)
  on.exit(if (is.null(old)) rm(".Random.seed", envir = globalenv()) else assign(".Random.seed", old, envir = globalenv()))
  set.seed(key)
  matrix(stats::rnorm(2 * n), ncol = 2)
}

# ---------------------------------------------------------------------------
# Pre-computed indexes and summaries
#
# Built once per R process when the data is loaded, then shared by every
# request (and every user) that process serves. Without this, the well
# list scanned all production rows once per well: fine for 14 wells,
# ~3 s for 1000 wells x 30 years.
# In a real app with a database, rebuild these when the data refreshes
# (e.g. a time-to-live check in ensure_data()).
# ---------------------------------------------------------------------------
build_indexes <- function() {
  p <- .cache$production
  # Row numbers of each well's production, for O(1) lookup by well id
  .cache$rows_by_well <- split(seq_len(nrow(p)), p$well_id)
  .cache$well_summary <- compute_well_summary(p, .cache$wells, .cache$rows_by_well)
  .cache$field_production <- new.env(parent = emptyenv())
  invisible(TRUE)
}
