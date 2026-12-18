# Well dashboard in Shiny + shiny.blueprint

The same analysis as the React + plumber app (it calls the same `wellprod`
functions), built as a Shiny app from [Blueprint](https://blueprintjs.com/)
React components via [`shiny.blueprint`](https://github.com/Appsilon/shiny.blueprint),
in Blueprint's dark theme.

```r
# from this folder
install.packages(c("shiny", "shiny.blueprint", "pkgload"))
shiny::runApp()
```

![overview](../../docs/blueprint-overview.png)
![well analysis](../../docs/blueprint-well.png)
![portfolio](../../docs/blueprint-portfolio.png)

Tested with shiny.blueprint 0.3.0 (Blueprint v5), shiny.react 0.4.0, shiny 1.8.0.

## What's in it

| Area | Elements |
|---|---|
| Navbar | View switcher (`ButtonGroup` of `Button`s), drop-down menus (`Popover` + `Menu`/`MenuItem`) for Data / View / Help |
| Sidebar | Field and well selectors (`HTMLSelect`), well snapshot with status `Tag` and sparkline, `Callout` |
| Overview | 6 KPI cards with sparklines and 12-month change; oil production stacked by field; clickable well map (`plotOutput(click=)` + toast); well table with per-row **Analyze** / **Details** buttons |
| Well analysis | Header with Arps model `ButtonGroup`, `Slider`, `NumericInput`; decline curve with economic limit; fit/reserves table, EUR `Callout`, `ProgressBar`; rate-vs-cumulative, water cut and GOR with smoothing-spline trends, producing-days chart |
| Portfolio | Type curve with P10/P50/P90 band; EUR by well (produced + remaining); field totals table |
| Overlays | Well details `Drawer`, About `Dialog`, `Toaster` notifications (reload, map selection) |
| Data menu | Reload data (with timing toast), CSV export of the well list and the selected well's production |

## Files

| File | Contents |
|---|---|
| `app.R` | UI layout and server logic |
| `R/helpers.R` | colours, formatting, `send()` / `set_input()` helpers for React event callbacks |
| `R/kpi.R` | KPI cards and inline-SVG sparklines |
| `R/plots.R` | the nine base-R plots (dark theme) |
| `R/data_prep.R` | field series, type curve, portfolio EUR |
| `www/app.css`, `www/app.js` | layout styles; a 5-line handler for menu-triggered downloads |

## Patterns worth knowing

* **Events from React to Shiny.** Blueprint components take JS callbacks. `send("nav", "well")`
  returns `JS("() => Shiny.setInputValue('nav', 'well', {priority: 'event'})")`, so any button or
  menu item can set an input. Use `triggerEvent("id")` when you only need "it was clicked".
* **No `update*()` functions.** Anything whose options or state change, such as the well list
  per field, active buttons or the drawer, is re-rendered from the server with
  `renderReact()`.
* **Named lists become JSON objects.** Children built with `lapply(split(...))` must be
  `unname()`d, or React fails with "Objects are not valid as a React child".
* **Hidden download links need `outputOptions(..., suspendWhenHidden = FALSE)`.**
* **Overlays** (`Popover`, `Drawer`, `Dialog`) use `usePortal = FALSE`, so they stay inside
  the `bp5-dark` container and inherit the dark theme.
* **Charts are server-rendered PNGs.** Blueprint has no charts, so every plot is base R. Changing
  a control re-draws the plot in R. The React app draws in the browser instead.
