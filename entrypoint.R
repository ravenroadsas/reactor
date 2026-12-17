# Entry point for Posit Connect (plumber looks for entrypoint.R when given a directory).
#
# Same pattern as golem's app.R: load the package from source, then return
# the router. Connect sees a plumber API; the API also serves the React app.
pkgload::load_all(export_all = FALSE, helpers = FALSE, attach_testthat = FALSE)
wellprod::create_api()
