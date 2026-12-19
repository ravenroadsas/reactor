# reactor: a React frontend on an R backend

This is a small, complete demo of a **React** user interface backed by an **R package**,
deployed to **Posit Connect** from **GitHub**. It is written for people who know Shiny well
and want to see how the same work is split when the UI is React.

The example is an **oil & gas well production dashboard**: 14 simulated wells in 3 fields,
monthly oil/gas/water volumes, and **Arps decline-curve analysis** (fit, forecast, EUR),
which is computed in R.

![screenshot](docs/screenshot.png)

**Look and feel:** a dark "control room" theme. It uses condensed uppercase labels,
monospace readouts, and safety amber for anything you can click. The fonts (IBM Plex) are
bundled with the app, so it also works on a Connect server with no internet access. Fluid
colours are oil = teal, gas = flare orange and water = blue. The usual green/red pair is
hard to tell apart for colour-blind users on a dark background. Well status
(Producing / Low rate / Shut-in) is always shown with an icon and a label. The status is
computed in R (`well_status()`), because thresholds are business rules.

---

## 1. Architecture in one picture

```mermaid
flowchart LR
  subgraph Browser
    R1["React app<br/>components + state"]
  end
  subgraph "Posit Connect: one plumber content item"
    P["plumber router<br/>wellprod::create_api()"]
    S["static files<br/>inst/www: compiled React"]
    A["R analysis functions<br/>fit_decline, well_summary, ..."]
  end
  R1 -- "GET ./  (HTML, JS, CSS)" --> S
  R1 -- "GET ./api/... (JSON)" --> P
  P --> A
```

* **One R package (`wellprod`)** holds everything that runs on the server:
  the data access, the analysis, and the HTTP API.
* **The React app** (`frontend/`) is compiled into `inst/www/`. The same plumber process
  that answers `/api/*` also serves the compiled files, so on Connect it is **one content
  item, one URL, one login**: no CORS settings, no second deployment.
* The browser and R talk over **plain HTTP + JSON**. Every call is a URL you can open in a
  browser or call with `curl`, and plumber generates Swagger docs at `/__docs__/`.

### From Shiny to this

| In Shiny you would… | Here you… | Where |
|---|---|---|
| write `server()` with `reactive()`s | write ordinary R functions that return data frames/lists | `R/analytics.R`, `R/decline.R` |
| connect inputs to outputs inside `server()` | expose each function as a GET endpoint; the "inputs" are URL parameters | `R/api.R` |
| use `selectInput`, `sliderInput` | use React state (`useState`) bound to `<select>` / `<input>` | `frontend/src/App.jsx`, `DeclinePanel.jsx` |
| rely on `reactive()` to rerun when inputs change | `useApi(path, params)` refetches when `path`/`params` change | `frontend/src/api.js` |
| use `renderPlot` / `plotlyOutput` | return JSON from R and draw it in the browser (Recharts) | `frontend/src/components/TimeChart.jsx` |
| use Shiny modules | use React components, which take props and raise events | `frontend/src/components/` |
| use `session$user` | read the `RStudio-Connect-Credentials` header | `/api/whoami` in `R/api.R` |
| deploy `app.R` with `pkgload::load_all()` (golem) | deploy `entrypoint.R` with `pkgload::load_all()` | `entrypoint.R` |

The main change in thinking: **R holds no UI state any more.** Each request is
independent: R receives parameters, computes, and returns data. Selection, sorting, the
log-scale toggle and loading spinners all live in the browser. Sorting the well table,
for example, never calls R.

---

## 2. Repository layout

```
reactor/
├── DESCRIPTION, NAMESPACE      # the R package "wellprod" (repo root = package root)
├── R/
│   ├── data.R                  # demo data (simulated; swap for DBI/odbc in real life)
│   ├── decline.R               # Arps decline: arps_rate(), fit_decline(), forecast_decline()
│   ├── analytics.R             # well/field summaries, well_decline() = fit + forecast + EUR
│   ├── waterflood.R            # waterflood sector: simulation, CRM fit, forecast, recommendation
│   ├── flood_console.R         # waterflood console JSON, rule-based agent, decision queue
│   └── api.R                   # create_api(): plumber router + static React files
├── tests/testthat/             # unit tests for the maths AND the API (in-process, no port)
├── entrypoint.R                # what Posit Connect runs (load_all + create_api)
├── inst/www/                   # compiled React app (build output, not committed on main)
├── frontend/                   # React source (Vite)
│   ├── vite.config.js          # dev proxy /api -> R, build output -> ../inst/www
│   └── src/
│       ├── api.js              # fetch helper + useApi() hook: the only place that talks to R
│       ├── App.jsx             # page layout and app-level state (field, selected well)
│       ├── components/         # KpiCards, WellTable, TimeChart, WellDetail, DeclinePanel
│       └── flood/              # waterflood console page (#/flood), glass theme
├── man/                        # roxygen2 help pages
├── docs/                       # screenshots + docs/waterflood-console.md (framework analysis)
├── deploy/write_manifest.R     # rsconnect::writeManifest() for git-backed deployment
├── examples/reactr-shiny/      # reactR: a React component as a Shiny input (comparison)
├── examples/blueprint-shiny/   # the same dashboard in Shiny + shiny.blueprint (comparison)
├── examples/shinychat-flood/   # the waterflood console in Shiny + bslib + shinychat (comparison)
├── examples/shinyreact-flood/  # the same React components on a Shiny server, with shinyreact (comparison)
├── bench/benchmark.R           # times every endpoint at any data scale
└── .github/workflows/ci-deploy.yml
```

`frontend/`, `deploy/` and `entrypoint.R` are listed in `.Rbuildignore`, so
`R CMD build` / `check` sees a normal R package.

### API endpoints

| Endpoint | Returns |
|---|---|
| `GET /api/health` | status, R version |
| `GET /api/whoami` | Connect user and groups (or `local-developer`) |
| `GET /api/fields` | one row per field: wells, current rates, cumulatives |
| `GET /api/wells?field=` | one row per well: header data, last-month rates, cumulatives |
| `GET /api/production?field=` | monthly volumes summed over wells |
| `GET /api/wells/{id}/production` | monthly history of one well |
| `GET /api/wells/{id}/decline?model=&forecast_months=&econ_limit=` | Arps fit parameters, fitted curve, forecast, remaining reserves, EUR |
| `GET /api/flood/overview?history_days=&horizon_days=&threshold=` | waterflood console: KPIs, trend + forecasts, map contours, connectivity, recommendation |
| `GET /api/flood/feed` | decision queue and activity feed (polled every 10 s) |
| `POST /api/flood/ask` `{question}` | the rule-based agent's answer |
| `POST /api/flood/actions/{id}/{endorse\|override}` `{reason}` | records a decision (override needs a reason) |

The waterflood console is a second page of the same React app, at
`#/flood`; see [docs/waterflood-console.md](docs/waterflood-console.md). A Shiny +
shinychat build of the same console is in `examples/shinychat-flood/`, and the same
React components on a Shiny server (Posit's shinyreact) in `examples/shinyreact-flood/`.

---

## 3. Running it locally

Requirements: R ≥ 4.1 with `plumber`, `jsonlite`, `pkgload` (and `testthat` for tests),
and Node.js ≥ 18.

**Development (two terminals, hot reload):**

```bash
# terminal 1: R API on :8000
Rscript -e 'pkgload::load_all(); run_api(port = 8000)'
#   (or in RStudio: load_all() then run_api())

# terminal 2: React dev server on :5173, proxying /api to R
cd frontend
npm install
npm run dev
```

Open http://localhost:5173. Edits to React files reload the page immediately. After an
edit to R code, restart terminal 1.

**Production-like (one process, as Connect runs it):**

```bash
cd frontend && npm run build && cd ..     # writes inst/www/
Rscript -e 'plumber::pr_run(plumber::plumb(dir = "."), port = 8000)'
```

Open http://localhost:8000 for the app, or http://localhost:8000/__docs__/ for Swagger.

**Tests:**

```bash
Rscript -e 'testthat::test_local()'
```

`tests/testthat/test-api.R` calls the router in-process (`pr$call(req)`), so API tests need
no running server.

---

## 4. Deploying to Posit Connect through GitHub

Connect's **git-backed deployment** reads a `manifest.json` from a branch and redeploys
when that branch gets a new commit. It does **not** run `npm`, so the compiled JavaScript
has to be committed somewhere. This repo uses a separate branch for it:

```
push to main ──► GitHub Actions ──► npm build + R tests + write manifest.json
                                         │
                                         ▼
                              branch `connect` (bundle only)
                                         │
                              Posit Connect polls the branch and redeploys
```

`main` keeps only source code. Build output and the manifest live only on `connect`.

**One-time setup on Connect:**

1. Push to the default branch once and let the `ci-deploy` workflow finish. This creates
   the `connect` branch.
2. In Connect: **Publish → Import from Git**, then choose this repository, branch `connect`,
   and directory `/`.
3. Set access (for example "All users – login required"). `/api/whoami` will then show
   the logged-in user.

**Notes:**

* The manifest is written in CI from **Posit Package Manager** binaries, so its package
  versions are real CRAN versions. Connect needs an R version that matches
  `manifest.json` (or a close one, depending on the server's version-matching setting).
  If your Connect server uses a different R minor version, pin it in the workflow
  (`r-version:` on `setup-r`).
* **Other options:** you can skip the branch and commit `inst/www/` + `manifest.json`
  on `main` (simpler, but build output ends up in the source history). Or you can deploy
  from Actions with `rsconnect::deployApp()` and a Connect API key stored as a GitHub
  secret (push-based, no polling).
* **Relative URLs matter.** On Connect the app lives at `/content/<guid>/`, not at `/`.
  That is why Vite uses `base: "./"` and the frontend calls `./api/...` rather than
  `/api/...`. This was tested behind a proxy that mimics that path.

---

## 5. React + R API vs. full Shiny: pros and cons

Both options assume the same R package with the analysis logic and the same Posit Connect
server. The difference is only in how the UI is built and how it talks to R.

| # | Topic | React + R (plumber) API | Full Shiny (golem / package) | Advantage |
|---|---|---|---|---|
| 1 | **Skills and languages** | Two languages and toolchains (R + JavaScript/npm). The team needs React skills. | One language. The team already knows it. | Shiny |
| 2 | **Speed to prototype** | Slower: endpoints, JSON shape, fetch code and components are all written by hand. | Very fast: inputs, `render*()` and the reactive graph are wired for you. | Shiny |
| 3 | **UI responsiveness** | Sorting, hovering, toggles, tabs and layout run in the browser with no trip to R. | Most interactions go to R and back over the websocket, unless you write custom JS. | React |
| 4 | **UI richness and branding** | Full control. You can use the whole React ecosystem (tables, maps, design systems). | Good with `bslib`/`htmlwidgets`. Custom or very interactive UIs hit limits and need JS anyway. | React |
| 5 | **State and reactivity** | You manage state and refetching yourself (`useState`, `useApi`). It's explicit, but more code. | The reactive graph handles dependencies and invalidation automatically. | Shiny |
| 6 | **Scaling on Connect** | Requests are stateless, so any R process can answer any request. It's easy to add processes and to cache responses. | Each user holds a session (memory, R process) for as long as the tab is open. Heavy apps need careful tuning of processes and connections. | React |
| 7 | **Server cost per user** | R works only while a request runs. Idle users cost nothing. | Every open tab keeps a live session on the server. | React |
| 8 | **Reuse of the backend** | The same API can serve other apps, Python, Power BI/Excel, scheduled jobs and other teams. | The logic is reachable only through the Shiny UI, unless you also build an API. | React |
| 9 | **Long jobs and live updates** | Needs a pattern: a job id plus polling, or SSE/websockets. There's no server push by default. | Built in: progress bars, `ExtendedTask`, `invalidateLater`, server-pushed updates. | Shiny |
| 10 | **Testing** | Clear contract: R functions and endpoints tested with `testthat`, UI with Playwright/Vitest. | `testServer()` and `shinytest2` work, but tests are tied to the reactive graph. | React (slight) |
| 11 | **Debugging** | Each call is a URL you can see in browser devtools, `curl`, or Swagger at `/__docs__/`. | `reactlog`, `browser()` inside `server()`. Harder to debug reactive chains. | React (slight) |
| 12 | **Deployment through GitHub** | Needs a build step: CI builds the JS and writes the manifest (`connect` branch here). | Commit `manifest.json` and Connect deploys. | Shiny |
| 13 | **Security surface** | Every endpoint can be called directly, so each one must validate its inputs and check authorization. | A smaller surface. Inputs can still be tampered with, but the reactive server limits what can be called. | Shiny (slight) |
| 14 | **Maintenance and dependencies** | npm packages change quickly and need regular updates and security patches (e.g. Dependabot). | R/CRAN dependencies are fewer and more stable. | Shiny |
| 15 | **Downloads and reports** | Possible (endpoints that return files), but each one is written by hand. | `downloadHandler()` plus R Markdown/Quarto reports are easy. | Shiny (slight) |
| 16 | **Hiring and handover** | There are many frontend developers, but the R side stays specialised. | The niche skill set (R + Shiny) is shared by the whole team. | Depends on team |

**Summary**

* **Stay with Shiny** for internal analytical tools built by R developers, with a moderate
  number of users and fast iteration. Also stay with it when you rely on long computations
  with progress or on server-pushed updates.
* **Choose React + R API** for apps with many users or heavy interaction, when the UI
  needs a custom or branded experience, when other systems should reuse the
  calculations, or when frontend developers are available.
* **Either way, keep the analysis in UI-free R functions** (like `R/decline.R`). That
  keeps the choice reversible: the same functions can sit behind `shiny::server()` or
  behind plumber endpoints.
* **There are middle-ground options:** Shiny with React components (`reactR`,
  `shiny.react`), or a Shiny app next to a plumber API for the parts that other systems
  need. `examples/reactr-shiny/` has a minimal reactR example: a React component used as
  an ordinary Shiny input. `examples/blueprint-shiny/` rebuilds the dashboard in Shiny
  with `shiny.blueprint` (Blueprint's dark theme), using the same `wellprod` functions. It has
  three views, menus, KPI cards with sparklines, a drawer, a dialog, toasts and nine custom
  plots (see its README).

---

## 6. Performance at scale: 1,000 wells × 30 years

The demo runs with 14 wells, but you can generate a larger dataset with environment
variables and time it with `bench/benchmark.R`:

```bash
Rscript bench/benchmark.R 1000 1996-01-01 1996-01-01   # 1000 wells, all with 30+ years
# or run the app at that scale:
WELLPROD_N_WELLS=1000 WELLPROD_START=1996-01-01 WELLPROD_LAST_FIRST_PROD=1996-01-01 \
  Rscript -e 'plumber::pr_run(plumber::plumb(dir = "."), port = 8000)'
```

Measured in this repo's dev container (one R 4.3 process, local network, headless Chromium).
Treat them as orders of magnitude, not as figures for your Connect server.

**Data:** 1,000 wells, 371,000 monthly rows, 30 MB as a data frame, about 200–240 MB
for the whole R process. Generating the data and building the indexes takes 2.3 s at
startup.

**R side (median time per call, including JSON serialisation):**

| Endpoint | Before optimisation | After | Response size |
|---|---|---|---|
| `/api/wells` (all 1,000) | 2,850 ms | 10 ms | 410 KB |
| `/api/fields` | 2,890 ms | 4 ms | <1 KB |
| `/api/production` (field total, 30 yrs) | 124 ms | 3 ms (after first call) | 35 KB |
| `/api/wells/{id}/production` | 4 ms | 4 ms | 60 KB |
| `/api/wells/{id}/decline` (fit + forecast) | 8–14 ms | 6–14 ms | 29 KB |

The "before" version built the well list by scanning every production row once per well,
which was fine for 14 wells and took about 3 s for 1,000. The fix (`build_indexes()` in
`R/data.R`) computes the summaries and a well → rows index once per R process. Every
request and every user served by that process shares them. A test checks that the results
match the old code exactly.

**Throughput of one R process** (mixed endpoints, parallel clients):

| Concurrent clients | Requests/s | p50 latency | p95 latency |
|---|---|---|---|
| 10 | ~113 | 88 ms | 128 ms |
| 50 | ~122 | 416 ms | 560 ms |

Plumber handles one request at a time per process, so about 120 requests/s is the ceiling
for a single process. Clicking a well costs 2 requests. To serve more users, raise **Max
processes** in the Connect runtime settings. Each process holds its own copy of the data
(about 200 MB here). Set **Min processes ≥ 1** so nobody waits for the startup load.

**Browser** (1,000 wells loaded, times include Playwright's own click overhead):

| Action | Whole table rendered | 50 rows per page + memoised rows |
|---|---|---|
| First load | ~1.0 s | ~0.5 s |
| Sort a column | ~280 ms | ~80 ms |
| Select a well (2 API calls + charts) | ~350 ms | ~235 ms |
| Change field | ~600 ms | ~430 ms |

The slow part in the browser was drawing 1,000 table rows, not the data. Sorting 1,000
objects takes under 1 ms. The table now shows 50 rows per page with a search box. Search,
sorting and paging run in the browser without calling R.

**What would matter next with real data:**

* **Loading from a database:** query once per process and cache it (as here), refreshing
  on a timer. Don't query per request. For much more history (daily data, tens of
  millions of rows), keep the data in DuckDB/Parquet or the warehouse, query it per
  request, and push aggregation into SQL.
* **Fitting all wells at once** (for example, an EUR column in the table) costs about
  10 ms × 1,000 wells, so about 10 s. Compute that in a scheduled job (Quarto/R script on
  Connect) and serve the stored results. Don't fit on request.
* **Response size:** `/api/wells` is 410 KB of JSON. It compresses about 8:1 with gzip if
  your proxy compresses responses. Otherwise, send fewer columns or page on the server.
* **Shiny comparison:** the R-side costs (and the fix) would be the same in Shiny. The
  differences are the ones in section 5. Here the table and charts are drawn in the
  browser, and each Shiny session would also hold its own reactive state on the server.

---

## 7. Ideas to extend the demo

* Replace `R/data.R` with a real DBI connection. Put credentials in Connect environment
  variables and read them with `Sys.getenv()`.
* Add a `POST` endpoint for type-curve fitting over a group of selected wells.
* Use `/api/whoami` groups for authorization (for example, only the reservoir team can
  see reserves).
* Add TypeScript and generate API types from plumber's OpenAPI spec (`/openapi.json`).
