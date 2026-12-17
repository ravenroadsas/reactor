test_that("arps_rate handles the three decline types", {
  expect_equal(arps_rate(0, 100, 0.1, 0.5), 100)
  expect_equal(arps_rate(10, 100, 0.1, 0), 100 * exp(-1))
  expect_equal(arps_rate(10, 100, 0.1, 1), 100 / 2)
})

test_that("fit_decline recovers known parameters from clean data", {
  t <- 0:47
  q <- arps_rate(t, qi = 800, di = 0.12, b = 0.9)
  fit <- fit_decline(t, q, "hyperbolic")
  expect_equal(fit$qi, 800, tolerance = 0.02)
  expect_equal(fit$di, 0.12, tolerance = 0.05)
  expect_equal(fit$b, 0.9, tolerance = 0.05)
  expect_gt(fit$r_squared, 0.999)
})

test_that("fixed-b models keep their b and ignore shut-in months", {
  t <- 0:23
  q <- arps_rate(t, 500, 0.05, 0)
  q[c(5, 10)] <- 0
  fit <- fit_decline(t, q, "exponential")
  expect_identical(fit$b, 0)
  expect_equal(fit$di, 0.05, tolerance = 0.01)
  expect_identical(fit_decline(t, q, "harmonic")$b, 1)
})

test_that("forecast stops at the economic limit", {
  fit <- list(qi = 100, di = 0.1, b = 0)
  fc <- forecast_decline(fit, t_start = 0, months = 600, econ_limit = 10)
  expect_true(all(fc$rate >= 10))
  expect_lt(nrow(fc), 600)
})
