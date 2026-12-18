# Shared helpers: formatting, colours, small Blueprint/Shiny glue.
# (Shiny sources every file in an app's R/ folder automatically.)

`%||%` <- function(a, b) if (is.null(a)) b else a   # base R has it only from 4.4

# Fluid colours (same as the React app) and field colours. Both sets were
# checked for colour-blind separation on Blueprint's dark card surface.
COL <- c(oil = "#00a888", gas = "#e76624", water = "#338ced", fit = "#c3c9d1")
FIELD_COL <- c("Eagle Ridge" = "#9887ef", "Red Mesa" = "#d28e05", "Sandstone Flats" = "#e24d8b")
# Status colours are reserved for well state and always paired with a
# shape/icon and a label.
STATUS <- list(
  "Producing" = list(col = "#0aac23", pch = 21, intent = "success", icon = "tick-circle"),
  "Low rate"  = list(col = "#fbb315", pch = 24, intent = "warning", icon = "warning-sign"),
  "Shut-in"   = list(col = "#dc3c3d", pch = 22, intent = "danger",  icon = "error")
)
TEXT <- "#d3d8de"; TEXT_2 <- "#abb3bf"; GRID <- "#404854"

fmt <- function(x, digits = 0) formatC(x, format = "f", digits = digits, big.mark = ",")
fmt_vol <- function(x) {   # vectorised: 1.23 MM / 45.6 M (oilfield M = thousand)
  ifelse(is.na(x), "\u2013",
         ifelse(abs(x) >= 1e6, paste(fmt(x / 1e6, 2), "MM"), paste(fmt(x / 1e3, 1), "M")))
}

# A JS callback that sets a Shiny input to a fixed value when an event
# fires (e.g. a button or menu item click). priority "event" makes repeated
# clicks with the same value still trigger observers.
send <- function(inputId, value) {
  JS(sprintf("() => Shiny.setInputValue('%s', %s, {priority: 'event'})",
             inputId, jsonlite::toJSON(value, auto_unbox = TRUE)))
}

# A JS callback that forwards part of a React event to a Shiny input.
set_input <- function(inputId, accessor = NULL) {
  JS(paste0("x => Shiny.setInputValue('", inputId, "', x", accessor, ")"))
}

status_tag <- function(status, ...) {
  s <- STATUS[[status]] %||% list(intent = "none", icon = "help")
  Tag(minimal = TRUE, intent = s$intent, icon = s$icon, ..., status)
}

section_title <- function(...) tags$div(class = "section-title", ...)
