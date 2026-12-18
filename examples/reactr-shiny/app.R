# Minimal reactR example: a React component used as a normal Shiny input.
#
# Run from this folder:  shiny::runApp()
# Tested with reactR 0.6.1, shiny 1.8.0.
# Needs: shiny, reactR, htmltools, pkgload (the wellprod package is loaded
# from the repository root for its demo data and decline functions).
library(shiny)
pkgload::load_all("../..", export_all = FALSE, helpers = FALSE, attach_testthat = FALSE, quiet = TRUE)
source("segmented_input.R")

ui <- fluidPage(
  titlePanel("reactR: a React component as a Shiny input"),
  sidebarLayout(
    sidebarPanel(
      selectInput("well", "Well", choices = wells()$well_id),        # classic Shiny input
      tags$label("Decline model"), tags$br(),
      segmentedInput("model", c("hyperbolic", "exponential", "harmonic")),  # React input
      tags$br(),
      actionButton("reset", "Reset model from the server"),
      tags$hr(),
      verbatimTextOutput("params")
    ),
    mainPanel(plotOutput("decline", height = 420))
  )
)

server <- function(input, output, session) {
  # input$model behaves exactly like any other input: reactives that use it
  # re-run when the user clicks a button in the React component.
  analysis <- reactive({
    req(input$model)
    p <- well_production(input$well)
    h <- p[which.max(p$oil_rate):nrow(p), ]          # fit from the peak month
    t <- h$month - h$month[1]
    list(h = h, t = t, fit = fit_decline(t, h$oil_rate, model = input$model))
  })

  output$decline <- renderPlot({
    a <- analysis()
    plot(a$h$month, a$h$oil_rate, log = "y", pch = 16, col = "#00a888",
         xlab = "Months on production", ylab = "Oil rate (bbl/d, log)",
         main = sprintf("%s: %s Arps fit", input$well, input$model))
    lines(a$h$month, arps_rate(a$t, a$fit$qi, a$fit$di, a$fit$b), lwd = 2)
  })

  output$params <- renderPrint({
    f <- analysis()$fit
    cat(sprintf("qi = %.0f bbl/d\nDi = %.1f %%/yr (1st-year effective)\nb  = %.2f\nR2 = %.3f",
                f$qi, f$di_annual_pct, f$b, f$r_squared))
  })

  # Server -> React: change the component's value from R.
  observeEvent(input$reset, updateSegmentedInput(session, "model", selected = "hyperbolic"))
}

shinyApp(ui, server)
