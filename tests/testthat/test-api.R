# Call the router in-process, without opening a port.
call_api <- function(pr, path, query = "") {
  req <- new.env()
  req$REQUEST_METHOD <- "GET"
  req$PATH_INFO <- path
  req$QUERY_STRING <- query
  # minimal stand-in for the request body stream (GET has no body)
  req$rook.input <- list(read = function(...) raw(0), rewind = function() 0)
  res <- pr$call(req)
  list(status = res$status, body = jsonlite::fromJSON(res$body))
}

test_that("API endpoints return JSON", {
  pr <- create_api(www_dir = "")

  r <- call_api(pr, "/api/health")
  expect_equal(r$status, 200)
  expect_equal(r$body$status, "ok")

  r <- call_api(pr, "/api/wells", "field=Red%20Mesa")
  expect_equal(nrow(r$body), 4)

  r <- call_api(pr, "/api/wells/ER-01/decline", "model=exponential&forecast_months=24")
  expect_equal(r$body$params$model, "exponential")
  expect_lte(nrow(r$body$forecast), 24)

  expect_equal(call_api(pr, "/api/wells/XX-00/production")$status, 404)
})

call_post <- function(pr, path, body) {
  json <- charToRaw(jsonlite::toJSON(body, auto_unbox = TRUE))
  req <- new.env()
  req$REQUEST_METHOD <- "POST"
  req$PATH_INFO <- path
  req$QUERY_STRING <- ""
  req$CONTENT_TYPE <- "application/json"
  req$HTTP_CONTENT_TYPE <- "application/json"
  req$rook.input <- local({
    done <- FALSE
    list(read = function(...) { if (done) raw(0) else { done <<- TRUE; json } },
         rewind = function() { done <<- FALSE; 0 })
  })
  res <- pr$call(req)
  list(status = res$status, body = jsonlite::fromJSON(res$body))
}

test_that("waterflood endpoints", {
  flood_reset()
  pr <- create_api(www_dir = "")
  r <- call_api(pr, "/api/flood/overview", "horizon_days=180&threshold=0.8")
  expect_equal(r$status, 200)
  expect_setequal(names(r$body), c("sector", "kpis", "trend", "target", "producers", "injectors",
                                   "map", "connectivity", "recommendation"))
  expect_equal(r$body$recommendation$injector, "I-14")
  expect_equal(dim(r$body$connectivity$matrix), c(4, 8))

  r <- call_post(pr, "/api/flood/ask", list(question = "what if we do nothing?"))
  expect_equal(r$status, 200)
  expect_match(r$body$text, "With no change")

  expect_equal(call_post(pr, "/api/flood/actions/A-001/approve", list())$status, 400)
  expect_equal(call_post(pr, "/api/flood/actions/A-001/override", list(reason = ""))$status, 409)
  r <- call_post(pr, "/api/flood/actions/A-001/endorse", list())
  expect_equal(r$body$status, "endorsed")
  expect_equal(r$body$decided_by, "local-developer")
  expect_equal(call_post(pr, "/api/flood/actions/A-001/endorse", list())$status, 409)
  flood_reset()
})
