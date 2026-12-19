# Adaptive waterflood console

![Waterflood console](waterflood-console.png)

A second page of the React app (`#/flood`) in a dark "glass" style, built
from a reference mockup of an agent-assisted waterflood dashboard. Names,
data and numbers are simulated and generic.

## What is on the page

| Area | What it shows | Where it comes from |
|---|---|---|
| Filter chips | Horizon, history window, breakthrough water cut, well type | React state → query parameters |
| Sector map | Wells, pressure contours, connectivity links, the recommended change (animated dashes) | SVG drawn in React; contour lines from `grDevices::contourLines()` in R |
| KPI tiles | Oil, water cut, injection, BHP; change vs 30 days earlier with icon + colour | `flood_overview()` |
| Trend | Sector oil and water cut; history, "do nothing" and "recommended plan" forecasts | CRM + water-cut models rolled forward |
| Well list | Rates and status (Active, Watch, Pending decision, Adaptive control) | `flood_overview()` |
| Agent card | Recommendation, breakthrough chart with the gap between scenarios, connectivity matrix, model details, chat | `flood_recommendation()`, `flood_ask()` |
| Oversight | Action card with ENDORSE / OVERRIDE (reason required), activity timeline | `flood_decide()`, `flood_feed()` polled every 10 s |

## The engineering behind it (R)

* **Simulation** (`simulate_waterflood()`): 4 injectors, 8 producers, 540
  days. Injection setpoints change every ~6 weeks; liquid rates follow a
  capacitance-resistance model; water cut is logistic in cumulative
  connected injection. One high-permeability channel (I-14 → P-07) is
  built in. The true parameters are kept so tests can check the fit.
* **CRM fit** (`fit_crm()`): per producer, connectivities `f` in \[0, 1\] and a
  time constant `tau`, least squares with `optim`. The test suite checks it
  finds the channel (fitted 0.47 vs true 0.48) and correlates > 0.85 with
  the true matrix.
* **Recommendation** (`flood_recommendation()`): the producer forecast to
  cross the breakthrough threshold first, the injector most connected to
  it, and four candidate shifts of that injector's water to the others
  (total injection unchanged). The pick is the largest deferral that loses
  ≤ 0.5% sector oil and raises no injector more than 25%. With the
  defaults: shift 30% of I-14 → P-07's 80% crossing is 26 days later, sector oil
  +1.3%, produced water −106 bwpd. All four options are shown, so the
  engineer sees the trade-off, not just the answer.
* **"Agent"** (`flood_ask()`): matches a few intents (why, alternatives,
  do nothing, oil impact, a well ID, the model) and answers only with
  numbers R computed. It is labelled "rule-based" on the page. Confidence
  shown is the model fit R², not an invented score.
* **Oversight**: actions wait for a person; overrides need a reason; the
  Connect user (`RStudio-Connect-Credentials` header) is recorded.

## Which framework fits this UI?

| | React + R API (this repo) | Shiny + bslib/custom CSS | Shiny + shiny.blueprint | Shiny + reactR widgets |
|---|---|---|---|---|
| Glass look (blur, gradients, glows) | Full control, plain CSS | Possible with a custom theme; fights Bootstrap defaults | Poor fit: Blueprint is a flat desktop-app look | Per-widget only |
| Custom map (contours, animated links, hover, click) | Native SVG + React state | `renderPlot` (static image) or htmlwidgets; click round-trips to R | Same as Shiny | One widget, good |
| Chat UX (bubbles, typing state, suggestions) | Straightforward | `shinychat` package covers this well | Possible, awkward | Possible |
| Streaming / server push | Polling (plumber has no websocket); SSE needs another server | **Native**: websocket, `shinychat` streams tokens | Native | Native |
| Approve / override workflow with audit | Explicit POSTs, easy to test | `observeEvent` + modal, fine | Fine | Fine |
| Many small interactions without server load | Client-side, R not involved | Each one is a round-trip | Each one is a round-trip | Inside the widget: client-side |
| Skills needed | React + R | R (+ CSS) | R | R + some React |

**Recommendation: React + R API**, for this kind of page. The value of the
mockup is in bespoke visual pieces (map, gradient band chart, heat-grid,
glass panels, a chat thread) that are first-class in React and second-class
in Shiny. The R side stays a normal, tested package: every number is a
function you can call from the console or a test.

**When Shiny is the better choice**: if the agent is a real LLM and you
want token streaming and server-pushed alerts with the least code. Shiny's
websocket and the `shinychat` package do that out of the box; with plumber
you poll (as here) or add another server for SSE/websockets. A good
middle path is Shiny for the shell and chat, with the map built as a single
reactR / htmlwidget component.

**shiny.blueprint** is not a fit for this look: its strength is dense,
desktop-style tooling (the `examples/blueprint-shiny` dashboard), not
glassmorphism.

## Built three ways: React + plumber, Shiny + shinychat, React + shinyreact

The same console also exists in Shiny
([examples/shinychat-flood](../examples/shinychat-flood)) and as the same
React components on a Shiny server with Posit's shinyreact package
([examples/shinyreact-flood](../examples/shinyreact-flood)). All three call
the same R functions.

![Shiny version](shinychat-flood.png)

![shinyreact version](shinyreact-flood.png)

What came out of building and testing all three:

| | React + plumber (`#/flood`) | Shiny + bslib + shinychat | React + shinyreact |
|---|---|---|---|
| Code for the UI | ~800 lines JSX/JS + 260 CSS, plus a JS build | ~540 lines R + 300 CSS, no build | The same React components + ~220 lines (page, entry, CSS) and ~150 lines R; JS build |
| Chat answers | Arrive whole (a "typing" indicator while waiting) | **Streamed** piece by piece (`chat_append` + async generator) | **Streamed** (`send_message` per piece; no chat component, so hand-made) |
| Another user's decision | Seen at the next poll (10 s) | **Pushed** to every open session within a second | **Pushed** within a second (shared `reactiveVal`) |
| Map | SVG: hover tooltips, animated link, instant filter | PNG redrawn on the server; click works, no hover | SVG, as the plumber version |
| Charts | Recharts: tooltips, shaded scenario band | Base R images; tooltips need plotly/echarts | Recharts, as the plumber version |
| Rich chat message (plot, table, chips) | Built by hand in React | shinychat renders UI elements and suggestion chips natively | Built by hand in React (shared) |
| Matching the glass mockup | Direct | Needed overrides for Bootstrap and shinychat markup | Direct |
| Load on R | Only API calls; stateless, spreads over processes | Every hover/filter/click is a round-trip | Only filter changes, questions and decisions; one session per tab |
| Backend reusable by other tools | Yes, it is an HTTP API | No | No |
| Team skills | React + R | R only | React + R |
| Maturity | plumber: stable | shinychat 0.5: young | shinyreact 0.1: experimental |

**Reading the table:** if the agent and live collaboration (streaming,
push) matter most and the team is R-only, the Shiny version is less code
and gets those for free. If the visual quality and interactivity of the map
and charts matter most, or other tools must call the backend, the
React + plumber version wins. shinyreact sits between them: the React page
unchanged, plus Shiny's streaming and push, at the price of a JS build and
Shiny's one-session-per-tab model; it is also the youngest of the three.

## Plugging in a real language model

The agent is deterministic on purpose: a regulated operation needs answers
that can be traced to numbers. If you add an LLM, keep that property:

1. Keep `flood_recommendation()` as the decision-maker. Give the model its
   output (`summarize_rec()` as JSON) and the well table as context, and ask
   it to explain and answer questions **only from those numbers**.
2. Call it from R inside `flood_ask()` (marked `LLM SEAM`). There is no
   official Anthropic SDK for R, so the call is a plain HTTPS POST to the
   Messages API (e.g. with `httr2`), the API key kept in a Connect
   environment variable, never in the browser.
3. Keep the endorse/override step. The model explains; a person decides.
4. For streamed answers, either switch this page to Shiny + `shinychat`,
   or return the full answer and keep the "typing" indicator (as now).

## Limits of the demo

* Data are simulated; the pressure field is schematic (superposed sources
  and sinks, rescaled), labelled as such on the map.
* CRM is fitted per producer without the "Σ f ≤ 1 per injector" constraint.
* The decision queue lives in R process memory. On Connect with more than
  one process per app, each process has its own queue: use a database
  (e.g. Postgres via `DBI`/`pool`) in a real deployment.
* Polling every 10 s is fine for a handful of users; for many, cache
  `flood_feed()` or move to a push channel.
