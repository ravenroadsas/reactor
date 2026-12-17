test_that("demo data is consistent", {
  w <- wells()
  p <- production_data()
  expect_equal(nrow(w), 14)
  expect_setequal(unique(p$well_id), w$well_id)
  expect_true(all(p$oil_bbl >= 0))
})

test_that("summaries add up", {
  s <- well_summary()
  f <- field_summary()
  expect_equal(sum(f$cum_oil_bbl), sum(s$cum_oil_bbl))
  expect_equal(nrow(well_summary("Red Mesa")), 4)
})

test_that("well_decline returns EUR = cumulative + remaining", {
  d <- well_decline("ER-02")
  expect_equal(d$eur_bbl, d$cum_oil_bbl + d$remaining_bbl, tolerance = 1)
  expect_null(well_decline("NOPE-99"))
})

test_that("well status follows the latest month", {
  expect_equal(well_status(0, 0), "Shut-in")
  expect_equal(well_status(30, 10), "Low rate")
  expect_equal(well_status(30, 100), "Producing")
  expect_true(all(well_summary()$status %in% c("Shut-in", "Low rate", "Producing")))
})

test_that("pre-computed summaries match the raw data at larger scale", {
  sim <- simulate_production(n_wells = 150, start = as.Date("1996-01-01"))
  rows <- split(seq_len(nrow(sim$production)), sim$production$well_id)
  s <- compute_well_summary(sim$production, sim$wells, rows)
  expect_equal(nrow(s), 150)
  expect_equal(sum(s$cum_oil_bbl), sum(sim$production$oil_bbl))
  one <- sim$production[sim$production$well_id == "RM-010", ]
  expect_equal(s$cum_gas_mcf[s$well_id == "RM-010"], sum(one$gas_mcf))
  expect_equal(s$last_oil_rate[s$well_id == "RM-010"], one$oil_rate[nrow(one)])
})
