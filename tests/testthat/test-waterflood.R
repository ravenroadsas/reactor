test_that("CRM fit recovers the simulated connectivity", {
  m <- flood_model()
  truth <- m$sim$truth$f
  est <- sapply(m$fits, function(x) x$crm$f)
  expect_equal(dim(est), dim(truth))
  expect_gt(cor(as.vector(est), as.vector(truth)), 0.85)
  # the high-permeability channel is found and dominates P-07
  expect_equal(names(which.max(est[, "P-07"])), "I-14")
  expect_lt(abs(est["I-14", "P-07"] - truth["I-14", "P-07"]), 0.05)
  expect_gt(min(sapply(m$fits, function(x) x$crm$r_squared)), 0.6)
})

test_that("shifting injection keeps total injection and defers breakthrough", {
  base <- injection_plan(30)
  plan <- injection_plan(30, "I-14", 0.3)
  expect_equal(sum(plan[1, ]), sum(base[1, ]))
  expect_equal(unname(plan[1, "I-14"]), unname(base[1, "I-14"]) * 0.7)

  rec <- flood_recommendation(180, 0.8)
  expect_equal(rec$producer, "P-07")
  expect_equal(rec$injector, "I-14")
  expect_true(rec$any_feasible)
  expect_gt(rec$best$deferral_days, 0)
  expect_gte(rec$best$oil_delta_pct, -0.5)
  expect_lte(rec$best$max_increase_pct, 25)
  # deferral grows with the size of the shift
  d <- vapply(rec$options, `[[`, 0, "deferral_days")
  expect_true(all(diff(d) >= 0))

  expect_equal(flood_recommendation(180, 0.9)$type, "none")
})

test_that("the agent answers from computed numbers", {
  rec <- flood_recommendation()
  expect_match(flood_ask("why I-14?")$text, "connectivity", fixed = TRUE)
  expect_match(flood_ask("show alternatives")$text, sprintf("%d%%", rec$best$cut_pct), fixed = TRUE)
  expect_match(flood_ask("tell me about P-03")$text, "^P-03")
  expect_match(flood_ask("hello")$text, "I can explain")
})

test_that("decisions are recorded once and overrides need a reason", {
  flood_reset()
  expect_error(flood_decide("A-001", "override", "tester", ""), "reason")
  a <- flood_decide("A-001", "endorse", "tester")
  expect_equal(a$status, "endorsed")
  expect_equal(a$decided_by, "tester")
  expect_error(flood_decide("A-001", "override", "tester", "late"), "already endorsed")
  expect_match(flood_feed()$activity[[1]]$text, "tester endorsed A-001")
  flood_reset()
})
