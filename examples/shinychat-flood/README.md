# Waterflood console in Shiny + bslib + shinychat

![Shiny version](../../docs/shinychat-flood.png)

The same screen as the React page (`#/flood` in the main app), built the
Shiny way so the two can be compared. Both call the same functions from the
`wellprod` package: `flood_overview()`, `flood_ask()`, `flood_decide()`,
`flood_feed()`. Only the UI layer differs.

```r
# from this folder
install.packages(c("shiny", "bslib", "shinychat", "coro", "promises", "later", "httr2", "pkgload"))
shiny::runApp()
```

Tested with shiny 1.16.1, bslib 0.12.0, shinychat 0.5.1, coro 1.1.0, httr2 1.3.0, R 4.3.

## Files

| File | What it does |
|---|---|
| `app.R` | Layout (bslib `page_fillable`, `layout_columns`, cards), server logic, shared decision state |
| `R/ui_parts.R` | KPI tiles, well list, decision cards, activity feed, the agent's opening message |
| `R/plots.R` | Base-R plots on a transparent background: map, trend, breakthrough chart |
| `R/streams.R` | `word_stream()`: an async generator that feeds text to `chat_append()` piece by piece |
| `R/llm.R` | Optional: Claude answers via the Messages API (raw HTTPS with httr2) when `ANTHROPIC_API_KEY` is set |
| `www/glass.css` | The React page's glass styles, plus overrides for bslib cards and shinychat |

## What Shiny does well here

* **Streaming chat.** `chat_append("chat", stream)` takes an async
  generator and shows each piece as it arrives; the R process serves other
  sessions in between. With a real model this is where tokens appear as
  they are generated. (The rule-based answers are computed instantly and
  streamed word by word only to show the effect.)
* **Server push, no polling code.** `decisions_version` is a
  `reactiveVal` created outside `server()`, so it is shared by every
  session in the process. When anyone endorses or overrides, every open
  browser re-renders its decision card, well list and feed, and gets a
  notification. Tested with two browsers: the second updated within a
  second, with no request from it.
* **Rich chat messages.** The opening message is a UI element: text, a
  plot (`htmltools::plotTag`), an HTML connectivity table, a collapsible
  details section, and suggestion chips that submit when clicked
  (`class = "suggestion submit"`).
* **Map → chat.** Clicking a well (`plotOutput(click =)` + `nearPoints()`)
  posts "Tell me about P-03" to the chat and answers it.
* **All R.** No JavaScript build, no second language, one file to deploy
  on Connect.

## Where it is weaker than the React page

* **The map and charts are images.** Every hover, filter or click redraws a
  PNG on the server. No hover tooltips or animated links without an
  htmlwidget (plotly, leaflet, echarts4r) or a reactR component.
* **Styling fights the framework.** The glass look needed overrides for
  Bootstrap cards, selects, notifications, modals and shinychat's own
  markup, which changes between shinychat versions (0.5 moved from custom
  elements to plain divs).
* **Each interaction is a round-trip** through one R process per session;
  React handles filtering, sorting and hover in the browser.
* **State in memory.** As in the React version, the decision queue lives
  in the R process; with several processes on Connect, use a database
  (and, for push across processes, a listener on it).

## Using a real model (optional, untested here)

Set `ANTHROPIC_API_KEY` (on Connect: an environment variable on the
content item). `R/llm.R` then sends the question, the conversation, and
the computed facts as JSON to the Claude Messages API and streams the
answer into the chat. The system prompt limits it to those facts; the
recommendation itself still comes from `flood_recommendation()`, and a
person still endorses or overrides.

R has no official Anthropic SDK, so this is a direct HTTPS call
(`httr2::req_perform_connection()` + `resp_stream_sse()`). It was not run
in this sandbox (no key, and the API host is outside its network), so
treat it as a starting point and try it with your own key.
