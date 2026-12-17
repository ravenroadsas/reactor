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
