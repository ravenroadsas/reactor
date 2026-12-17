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
│   └── api.R                   # create_api(): plumber router + static React files
├── tests/testthat/             # unit tests for the maths AND the API (in-process, no port)
├── entrypoint.R                # what Posit Connect runs (load_all + create_api)
├── inst/www/                   # compiled React app (build output, not committed on main)
├── frontend/                   # React source (Vite)
│   ├── vite.config.js          # dev proxy /api -> R, build output -> ../inst/www
│   └── src/
│       ├── api.js              # fetch helper + useApi() hook: the only place that talks to R
│       ├── App.jsx             # page layout and app-level state (field, selected well)
│       └── components/         # KpiCards, WellTable, TimeChart, WellDetail, DeclinePanel
├── deploy/write_manifest.R     # rsconnect::writeManifest() for git-backed deployment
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
  need.

---

## 6. Ideas to extend the demo

* Replace `R/data.R` with a real DBI connection. Put credentials in Connect environment
  variables and read them with `Sys.getenv()`.
* Add a `POST` endpoint for type-curve fitting over a group of selected wells.
* Use `/api/whoami` groups for authorization (for example, only the reservoir team can
  see reserves).
* Add `memoise` caching around expensive fits.
* Add TypeScript and generate API types from plumber's OpenAPI spec (`/openapi.json`).
