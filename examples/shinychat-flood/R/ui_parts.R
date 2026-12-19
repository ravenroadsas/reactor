# UI pieces built in R: KPI tiles, well list, decision cards, activity feed,
# and the agent's opening chat message.

COL <- list(oil = "#00a888", water = "#338ced", injector = "#338ced", producer = "#00a888",
            plan = "#9887ef", baseline = "#c3c9d1", action = "#f2a600", contour = "#7fb6ff",
            text = "#e6ecf5", text2 = "#a9b4c6", grid = "#ffffff14")

`%||%` <- function(a, b) if (is.null(a)) b else a   # base R only has it from 4.4

fmt <- function(x, digits = 0) formatC(x, format = "f", digits = digits, big.mark = ",")
signed <- function(x, digits = 0) paste0(if (x > 0) "+" else "", fmt(x, digits))

kpi_boxes <- function(k) {
  tile <- function(label, now, before, unit, digits = 0, scale = 1, good = NULL, delta = "pct") {
    diff <- now - before
    shown <- switch(delta, pct = 100 * diff / before, diff)
    dir <- if (diff > 0) "up" else if (diff < 0) "down" else "flat"
    tone <- if (is.null(good) || dir == "flat") "neutral" else if (dir == good) "good" else "bad"
    div(class = "glass fl-kpi",
        div(class = "fl-kpi-label", label),
        div(class = "fl-kpi-value", fmt(now * scale, digits), tags$small(unit)),
        div(class = paste("fl-kpi-delta", tone),
            span(`aria-hidden` = "true", switch(dir, up = "\u25b2", down = "\u25bc", "\u25a0")),
            paste0(signed(shown, if (delta == "abs") 0 else 1),
                   switch(delta, pct = "%", pts = " pts", paste0(" ", unit))),
            span(class = "muted", " vs 30 d ago")))
  }
  div(class = "fl-kpis",
      tile("Total oil production", k$oil_bopd$value, k$oil_bopd$previous, "bopd", good = "up"),
      tile("Water cut", k$water_cut_pct$value, k$water_cut_pct$previous, "%", 1, good = "down", delta = "pts"),
      tile("Injection", k$injection_bwpd$value, k$injection_bwpd$previous, "kbwd", 1, scale = 1e-3),
      tile("Avg producer BHP", k$bhp_psi$value, k$bhp_psi$previous, "psi", delta = "abs"))
}

STATUS <- list(Active = c("\u25cf", "ok"), Watch = c("\u25b2", "warn"), `High water cut` = c("\u25c6", "warn"),
               `Pending decision` = c("?", "warn"), `Adaptive control` = c("\u25ce", "info"), `Shut-in` = c("\u25a0", "off"))

well_list <- function(ov, type) {
  inj <- ov$injectors; prod <- ov$producers
  rows <- list()
  if (type != "producer") rows <- c(rows, lapply(seq_len(nrow(inj)), function(i) list(
    id = inj$well_id[i], inj = TRUE, status = inj$status[i],
    metric = tagList(fmt(inj$injection_bwpd[i]), tags$small(" bwpd")))))
  if (type != "injector") rows <- c(rows, lapply(seq_len(nrow(prod)), function(i) list(
    id = prod$well_id[i], inj = FALSE, status = prod$status[i],
    metric = tagList(fmt(prod$oil_bopd[i]), tags$small(" bopd \u00b7 "), fmt(prod$water_cut_pct[i]), tags$small("% WC")))))
  div(class = "fl-wells", lapply(rows, function(r) {
    st <- STATUS[[r$status]] %||% STATUS$Active
    div(class = "fl-well-row",
        span(class = "fl-well-icon", style = paste0("color:", if (r$inj) COL$injector else COL$producer),
             if (r$inj) "\u25b2" else "\u25cf"),
        span(class = "fl-well-id", r$id),
        span(class = "fl-well-metric", r$metric),
        span(class = paste("fl-status", st[2]), paste(st[1], r$status)))
  }))
}

# Buttons report the action id through Shiny.setInputValue, so one
# observer handles any number of cards.
action_card <- function(a) {
  pending <- a$status == "pending"
  btn <- function(input, cls, label) tags$button(
    type = "button", class = paste("fl-btn", cls), label,
    onclick = sprintf("Shiny.setInputValue('%s', '%s', {priority: 'event'})", input, a$id))
  div(class = paste("fl-action", a$status),
      div(class = "fl-action-top", span(class = "fl-action-id", a$id),
          span(class = paste("fl-action-status", a$status),
               switch(a$status, pending = "? Awaiting decision", endorsed = "\u2713 Endorsed", "\u2715 Overridden"))),
      div(class = "fl-action-title", a$title),
      div(class = "fl-action-detail", a$detail),
      div(class = "fl-meta", sprintf("Model fit R\u00b2 %.2f", a$confidence)),
      if (pending) div(class = "fl-action-buttons", btn("endorse", "endorse", "Endorse"), btn("override", "override", "Override"))
      else div(class = "fl-meta decided",
               sprintf("%s by %s", if (a$status == "endorsed") "Endorsed" else "Overridden", a$decided_by),
               if (!is.null(a$reason)) sprintf(" \u00b7 \u201c%s\u201d", a$reason)))
}

ago <- function(iso) {
  s <- as.numeric(difftime(Sys.time(), as.POSIXct(iso, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), units = "secs"))
  if (s < 60) "just now" else if (s < 3600) sprintf("%d min ago", s %/% 60) else if (s < 86400) sprintf("%d h ago", s %/% 3600)
  else format(as.Date(substr(iso, 1, 10)), "%b %d")
}

KIND <- list(agent = c("\u25c8", "Agent"), alert = c("\u25b2", "Alert"), model = c("\u223f", "Model"),
             telemetry = c("\u2301", "Telemetry"), decision = c("\u2713", "Decision"))

activity_list <- function(items) {
  tags$ol(class = "fl-activity", lapply(items, function(e) {
    k <- KIND[[e$kind]] %||% KIND$agent
    tags$li(class = paste0("k-", e$kind), span(class = "fl-dot", k[1]),
            div(div(class = "fl-act-text", e$text), div(class = "fl-meta", paste(k[2], "\u00b7", ago(e$time)))))
  }))
}

connectivity_table <- function(cx, rec) {
  m <- cx$matrix; mx <- max(m)
  tags$table(class = "fl-cx",
    tags$tr(tags$th(""), lapply(cx$producers, tags$th)),
    lapply(seq_along(cx$injectors), function(r) tags$tr(
      tags$th(cx$injectors[r]),
      lapply(seq_along(cx$producers), function(c) {
        f <- m[r, c]
        hot <- identical(rec$injector, cx$injectors[r]) && identical(rec$producer, cx$producers[c])
        tags$td(class = paste(if (hot) "hot", if (f / mx > 0.55) "dark"),
                style = sprintf("background: rgba(51,140,237,%.2f)", 0.06 + 0.9 * f / mx),
                title = sprintf("%s \u2192 %s: %.2f", cx$injectors[r], cx$producers[c], f),
                if (f >= 0.005) sub("^0", "", sprintf("%.2f", f)) else "\u00b7")
      }))))
}

options_table <- function(rec) {
  tags$table(class = "fl-table",
    tags$tr(tags$th("Shift"), tags$th("Deferral"), tags$th("Oil, bopd"), tags$th("Water, bwpd"), tags$th("Max raise"), tags$th("")),
    lapply(rec$options, function(o) tags$tr(class = if (o$cut_pct == rec$cut_pct) "pick",
      tags$td(paste0(o$cut_pct, "%")),
      tags$td(paste0(if (o$deferral_open) "\u2265 ", o$deferral_days, " d")),
      tags$td(sprintf("%s (%s%%)", signed(o$oil_delta_bopd), signed(o$oil_delta_pct, 1))),
      tags$td(signed(o$water_delta_bwpd)),
      tags$td(paste0("+", fmt(o$max_increase_pct), "%")),
      tags$td(if (o$cut_pct == rec$cut_pct) "\u25c0 picked" else if (!o$feasible) "outside limits"))))
}

# Clickable suggestions: shinychat submits the text when one is clicked.
suggestions <- function(rec) {
  qs <- if (identical(rec$type, "none")) c("What if we do nothing?", "Explain the model", "P-07")
        else c(sprintf("Why %s?", rec$injector), "Show alternatives", "What if we do nothing?", "Impact on oil", rec$producer)
  div(class = "fl-suggest", lapply(qs, function(q) span(class = "suggestion submit", q)))
}

# The agent's first message: a UI element, not just text.
opening_message <- function(ov) {
  rec <- ov$recommendation
  if (identical(rec$type, "none")) return(tagList(tags$p(rec$text), suggestions(rec)))
  tagList(
    tags$p(rec$message),
    div(class = "fl-meta", sprintf("model fit R\u00b2 %.2f \u00b7 horizon %d d", rec$crm_r2, rec$horizon_days)),
    div(class = "fl-ev-title", sprintf("Breakthrough forecast \u00b7 %s water cut", rec$producer)),
    htmltools::plotTag(plot_breakthrough(ov), alt = sprintf("%s water cut forecast, with and without the plan", rec$producer),
                       width = 620, height = 230, pixelratio = 2, deviceArgs = list(bg = "transparent"), attribs = list(style = "width:100%;height:auto;")),
    div(class = "fl-ev-title", "Inter-well connectivity (fitted CRM gains)"),
    connectivity_table(ov$connectivity, rec),
    tags$details(class = "fl-model",
      tags$summary("View model details and alternatives"),
      tags$p(tags$b("Liquid rate (CRM): "),
             sprintf("q(t) = a\u00b7q(t\u22121) + (1\u2212a)\u00b7\u03a3 f\u1d62\u00b7I\u1d62(t), a = exp(\u22121/\u03c4). For %s: \u03c4 = %.1f d, R\u00b2 = %.2f, f(%s) = %.2f (%d%% of its support).",
                     rec$producer, rec$tau_days, rec$crm_r2, rec$injector, rec$connectivity, rec$share_pct)),
      tags$p(tags$b("Scenarios: "), sprintf("move a share of %s's water to %s (total injection unchanged). Limits: oil loss \u2264 0.5%%, no injector raised more than 25%%.",
                                            rec$injector, paste(rec$receivers, collapse = ", "))),
      options_table(rec)),
    suggestions(rec))
}
