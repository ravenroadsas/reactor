# Waterflood console with shinyreact (React UI, Shiny server)

![shinyreact version](../../docs/shinyreact-flood.png)

The third build of the same screen, using Posit's
[shinyreact](https://github.com/posit-dev/shinyreact) package (0.1.0,
September 2026, marked experimental). The browser runs the **same React
components** as the plumber version (`frontend/src/flood`, imported here,
not copied). R calls the **same functions** from the `wellprod` package.
Only the channel between them changes: Shiny's websocket instead of HTTP
requests.

```r
# from this folder
install.packages(c("shiny", "shinyreact", "coro", "promises", "later", "jsonlite", "httr2", "pkgload"))
shiny::runApp()
```

`www/ui.js` and `www/ui.css` are committed, so the app runs (and deploys
to Connect) without Node. After changing any React code, rebuild them:

```sh
npm install
npm run build     # or: npm run watch, while shiny::runApp() is running
```

Tested with shiny 1.16.1, shinyreact 0.1.0, coro 1.1.0, R 4.3, Chromium.

## Files

| File | What it does |
|---|---|
| `app.R` | `page_react()`, the outputs (`reactive_output()`), the chat and decision handlers, shared decision state |
| `src/ui.jsx` | Entry point: mounts the page with shinyreact's React |
| `src/FloodApp.jsx` | The page: the plumber version's `FloodPage.jsx` with `useApi`/`usePoll`/`postJson` replaced by shinyreact hooks |
| `src/extra.css` | Toasts and the "recalculating" dim; everything else is `frontend/src/flood/flood.css` |
| `vite.config.js` | Builds `www/ui.js` as one IIFE, with React taken from `window.shinyreact` (not bundled) |
| `R/streams.R` | `pipe_stream()`: sends each piece of an answer with `send_message()` |
| `R/llm.R` | Optional: Claude answers when `ANTHROPIC_API_KEY` is set (same file as the shinychat example) |

## How data moves

| | React + plumber | React + shinyreact (this folder) |
|---|---|---|
| Filters | Query string of `GET /api/flood/overview` | `useShinyInput("horizon_days", 180)` → `input$horizon_days` |
| Overview | `useApi("/flood/overview")` | `output$overview <- reactive_output(...)` → `useShinyOutputValue("overview")` |
| Feed | `usePoll("/flood/feed", 10000)` | `output$feed`, invalidated by a shared `reactiveVal` (push) and every 10 s (heartbeat) |
| Chat | `POST /api/flood/ask` → whole answer | `input$ask` → R sends `chat_chunk` messages, then `chat_done` |
| Decision | `POST /api/flood/actions/<id>/<decision>` | `input$decide` → `decide_result` message; a `toast` message to every session |
| User | `RStudio-Connect-Credentials` header | `session$user` |

shinyreact has no request/response call and no chat component, so the
chat and decisions use a small pattern in `FloodApp.jsx`: the browser
sends an event input carrying a `nonce`, and resolves a promise when R
sends a message back with the same `nonce`. About 30 lines.

Three details that matter:

* **Keep React out of the bundle.** shinyreact loads React 19 on the page,
  and its hooks only work with that copy. `vite.config.js` maps `react` to
  `window.shinyreact.React`. With a second React bundled, the hooks return
  nothing and no error is shown.
* **JSON shape.** Shiny's serializer turns data frames into column arrays;
  plumber (and the React components) use arrays of rows. `as_json()` in
  `app.R` serializes like plumber does and Shiny passes the result through
  unchanged.
* **Inputs start as NULL** in R until the browser sends its first value,
  hence the `%||%` defaults.

## What this version gets

* **The React page, unchanged.** SVG map with hover, Recharts tooltips and
  scenario band, instant client-side filtering. Visually identical to the
  plumber version (compare the screenshots).
* **Streaming and push, like Shiny.** Answers appear piece by piece. A
  decision in one browser updates every other open browser (card, pending
  count, feed) and shows a toast, within a second, with no polling. Tested
  with two browsers.
* **One R process, no API to design.** No routes, status codes or CORS;
  inputs and outputs are named channels as in any Shiny app.
* **Connect runs it as a normal Shiny app.** With `www/` committed, no
  Node is needed there. (As in the shinychat example, `app.R` loads the
  package with `pkgload::load_all("../..")`; for a real deployment install
  `wellprod` as a package and call `library(wellprod)` instead.)

## What it costs

* **Two toolchains again.** React, npm and a build step, as in the plumber
  version, and a stale `www/ui.js` is easy to forget.
* **Shiny's scaling model.** One websocket and one R session per browser
  tab, and the R process is shared, unlike stateless plumber calls that
  Connect can spread over processes.
* **The backend is not an API.** Other tools (Python, Power BI, scheduled
  jobs) cannot call it; with plumber they can.
* **Young package.** 0.1.0, experimental; the docs say the API may change.
* **State in memory**, as in the other two versions: with several R
  processes on Connect, decisions need a database.

## Using a real model (optional, untested here)

As in the shinychat example: set `ANTHROPIC_API_KEY` and `R/llm.R` streams
Claude's answer, from the same computed numbers, through the same
`chat_chunk` messages. It was not run in this sandbox (no key, and the API
host is outside its network).
