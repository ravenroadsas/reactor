# ---------------------------------------------------------------------------
# The HTTP layer: plumber router
#
# Shiny analogy:
#   * In Shiny, `server()` reacts to inputs and calls `render*()`.
#   * Here, each endpoint is a plain function: the React app sends the
#     "inputs" as URL parameters, R returns JSON, React draws it.
#
# The router is built programmatically (not with #* annotations in a
# loose file) so it lives inside the package, is documented, and is
# testable like any other function.
# ---------------------------------------------------------------------------

#' Build the plumber API (and static React app)
#'
#' @param www_dir Directory with the compiled React app. Defaults to the
#'   copy shipped in the package (`inst/www`).
#' @return A plumber router.
#' @export
create_api <- function(www_dir = system.file("www", package = "wellprod")) {
  json <- plumber::serializer_unboxed_json(na = "null", digits = NA)

  pr <- plumber::pr()

  pr <- plumber::pr_get(pr, "/api/health", serializer = json,
    function() list(status = "ok", time = format(Sys.time(), tz = "UTC", usetz = TRUE),
                    r_version = R.version.string))

  pr <- plumber::pr_get(pr, "/api/whoami", serializer = json, function(req) connect_user(req))

  pr <- plumber::pr_get(pr, "/api/fields", serializer = json,
    function() field_summary())

  pr <- plumber::pr_get(pr, "/api/wells", serializer = json,
    function(field = "") well_summary(field))

  pr <- plumber::pr_get(pr, "/api/production", serializer = json,
    function(field = "") field_production(field))

  pr <- plumber::pr_get(pr, "/api/wells/<well_id>/production", serializer = json,
    function(well_id, res) {
      out <- well_production(well_id)
      if (is.null(out)) return(not_found(res, well_id))
      out
    })

  pr <- plumber::pr_get(pr, "/api/wells/<well_id>/decline", serializer = json,
    function(well_id, res, model = "hyperbolic", forecast_months = "120", econ_limit = "5") {
      model <- match.arg(model, c("hyperbolic", "exponential", "harmonic"))
      months <- min(600, max(1, as.integer(forecast_months)))
      limit <- max(0, as.numeric(econ_limit))
      out <- well_decline(well_id, model = model, forecast_months = months, econ_limit = limit)
      if (is.null(out)) return(not_found(res, well_id))
      out
    })

  # --- Waterflood console (see R/waterflood.R and R/flood_console.R) ---
  num <- function(x, lo, hi, default) {
    x <- suppressWarnings(as.numeric(x))
    if (length(x) != 1 || is.na(x)) default else min(hi, max(lo, x))
  }
  pr <- plumber::pr_get(pr, "/api/flood/overview", serializer = json,
    function(history_days = "180", horizon_days = "180", threshold = "0.8") {
      flood_overview(history_days = num(history_days, 30, 540, 180),
                     horizon_days = num(horizon_days, 30, 365, 180),
                     threshold = num(threshold, 0.5, 0.94, 0.8))
    })

  pr <- plumber::pr_get(pr, "/api/flood/feed", serializer = json, function() flood_feed())

  # POST bodies are JSON; plumber passes their fields as arguments.
  pr <- plumber::pr_post(pr, "/api/flood/ask", serializer = json,
    function(question = "", horizon_days = 180, threshold = 0.8) {
      flood_ask(substr(as.character(question), 1, 500),
                horizon_days = num(horizon_days, 30, 365, 180),
                threshold = num(threshold, 0.5, 0.94, 0.8))
    })

  pr <- plumber::pr_post(pr, "/api/flood/actions/<id>/<decision>", serializer = json,
    function(id, decision, req, res, reason = "") {
      if (!decision %in% c("endorse", "override")) {
        res$status <- 400
        return(list(error = "decision must be endorse or override"))
      }
      tryCatch(flood_decide(id, decision, user = connect_user(req)$user,
                            reason = substr(as.character(reason), 1, 300)),
               error = function(e) { res$status <- 409; list(error = conditionMessage(e)) })
    })

  # Serve the compiled React app: index.html at "/" and the bundled
  # JS/CSS under "/assets". Mounting only these (not a catch-all "/")
  # keeps /api/* and plumber's /__docs__/ reachable.
  if (nzchar(www_dir) && file.exists(file.path(www_dir, "index.html"))) {
    index_html <- paste(readLines(file.path(www_dir, "index.html"), warn = FALSE), collapse = "\n")
    pr <- plumber::pr_get(pr, "/", serializer = plumber::serializer_html(),
      function() index_html)
    pr <- plumber::pr_static(pr, "/assets", file.path(www_dir, "assets"))
  } else {
    pr <- plumber::pr_get(pr, "/", serializer = plumber::serializer_html(), function() {
      paste0(
        "<h2>wellprod API is running</h2>",
        "<p>The React app has not been built yet. Run <code>npm run build</code> in ",
        "<code>frontend/</code>, or use the Vite dev server (<code>npm run dev</code>).</p>",
        "<p>API docs: <a href='__docs__/'>__docs__/</a></p>"
      )
    })
  }

  pr
}

# Posit Connect forwards the viewer's identity in a header when the
# content requires login. Locally it is absent.
connect_user <- function(req) {
  creds <- req$HTTP_RSTUDIO_CONNECT_CREDENTIALS
  if (is.null(creds) || !nzchar(creds)) {
    return(list(user = "local-developer", groups = list(), on_connect = FALSE))
  }
  info <- jsonlite::fromJSON(creds)
  list(user = info$user, groups = as.list(info$groups), on_connect = TRUE)
}

not_found <- function(res, well_id) {
  res$status <- 404
  list(error = paste0("Unknown well: ", well_id))
}

#' Run the API locally
#'
#' @param port Port to listen on. The Vite dev server proxies `/api` here.
#' @param ... Passed to [plumber::pr_run()].
#' @export
run_api <- function(port = 8000, ...) {
  plumber::pr_run(create_api(), port = port, ...)
}

utils::globalVariables(c("oil_bbl", "gas_mcf", "water_bbl"))
