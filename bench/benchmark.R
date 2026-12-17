# Performance check: time every API endpoint in-process (R work + JSON
# serialisation, no network). Run from the repo root:
#
#   Rscript bench/benchmark.R              # demo scale (14 wells, ~6 yrs)
#   Rscript bench/benchmark.R 1000 1996-01-01             # wells start 1996-2024
#   Rscript bench/benchmark.R 1000 1996-01-01 1996-01-01  # all wells: 30+ years
#
args <- commandArgs(trailingOnly = TRUE)
Sys.setenv(
  WELLPROD_N_WELLS = if (length(args) >= 1) args[1] else "14",
  WELLPROD_START   = if (length(args) >= 2) args[2] else "2021-01-01",
  WELLPROD_LAST_FIRST_PROD = if (length(args) >= 3) args[3] else "2024-06-01"
)
suppressMessages(pkgload::load_all(quiet = TRUE))

t_load <- system.time(production_data())[["elapsed"]]
p <- production_data()
cat(sprintf("Data: %d wells, %s monthly rows, %.1f MB in memory, built in %.2f s\n\n",
            nrow(wells()), format(nrow(p), big.mark = ","),
            as.numeric(utils::object.size(p)) / 1e6, t_load))

pr <- create_api(www_dir = "")
call <- function(path, query = "") {
  req <- new.env()
  req$REQUEST_METHOD <- "GET"; req$PATH_INFO <- path; req$QUERY_STRING <- query
  req$rook.input <- list(read = function(...) raw(0), rewind = function() 0)
  pr$call(req)
}
time_it <- function(path, query = "", n = 5) {
  call(path, query)                       # warm-up (fills caches)
  t <- vapply(seq_len(n), function(i) system.time(res <- call(path, query))[["elapsed"]], 0)
  res <- call(path, query)
  data.frame(endpoint = paste0(path, if (nzchar(query)) paste0("?", query) else ""),
             median_ms = round(1000 * stats::median(t)),
             kb = round(nchar(res$body, type = "bytes") / 1024),
             status = res$status)
}

w1 <- wells()$well_id[1]
fld <- wells()$field[1]
out <- rbind(
  time_it("/api/fields"),
  time_it("/api/wells"),
  time_it("/api/wells", paste0("field=", utils::URLencode(fld))),
  time_it("/api/production"),
  time_it("/api/production", paste0("field=", utils::URLencode(fld))),
  time_it(paste0("/api/wells/", w1, "/production")),
  time_it(paste0("/api/wells/", w1, "/decline")),
  time_it(paste0("/api/wells/", w1, "/decline"), "model=exponential&forecast_months=360")
)
options(width = 200)
print(out, row.names = FALSE)
