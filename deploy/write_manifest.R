# Writes manifest.json for Posit Connect git-backed deployment.
#
# Run from the repository root AFTER `npm run build` (so inst/www exists):
#   Rscript deploy/write_manifest.R
#
# rsconnect records the exact version of every R package installed in
# this library, so run it in an environment that mirrors what you want on
# Connect (CI does this with Posit Package Manager binaries).
rsconnect::writeManifest(
  appDir = ".",
  # No appPrimaryDoc: rsconnect detects entrypoint.R and sets appmode "api".
  appFiles = c(
    "DESCRIPTION", "NAMESPACE", "LICENSE", "entrypoint.R",
    list.files("R", full.names = TRUE),
    list.files("inst", recursive = TRUE, full.names = TRUE)
  )
)
