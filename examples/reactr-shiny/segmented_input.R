# R side of the reactR input. In a package these two functions would live
# in R/ (exported) and the JS/CSS in inst/www/, found with system.file().

#' A segmented button input rendered by React
#'
#' @param inputId Shiny input id; read the value as `input[[inputId]]`.
#' @param choices Character vector of options.
#' @param selected Initially selected option.
segmentedInput <- function(inputId, choices, selected = choices[1]) {
  reactR::createReactShinyInput(
    inputId = inputId,
    class = "segmented-input",                 # must match the JS selector
    dependencies = htmltools::htmlDependency(
      name = "segmented-input",
      version = "1.0.0",
      src = c(file = normalizePath("www")),
      script = "segmented-input.js",
      stylesheet = "segmented-input.css"
    ),
    default = selected,                        # initial `value` prop
    configuration = list(choices = as.list(choices)),  # `configuration` prop (as.list: always a JSON array)
    container = htmltools::tags$div
  )
}

#' Change the value (and optionally the choices) from the server
updateSegmentedInput <- function(session, inputId, selected = NULL, choices = NULL) {
  message <- list()
  if (!is.null(selected)) message$value <- selected
  if (!is.null(choices)) message$configuration <- list(choices = as.list(choices))
  session$sendInputMessage(inputId, message)
}
