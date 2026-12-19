# ---------------------------------------------------------------------------
# Waterflood console: the JSON the React page draws, the scripted agent,
# and the decision queue (endorse / override) with its activity feed.
#
# The "agent" is deterministic: it matches a few intents in the question
# and answers from the numbers in flood_recommendation(). It never makes
# up a figure. Where a real LLM would plug in is marked LLM SEAM below.
#
# State (actions, activity) lives in memory in the R process. On Posit
# Connect with several processes per app, each process would have its
# own queue: a real deployment keeps it in a database.
# ---------------------------------------------------------------------------

flood_state <- function() {
  if (is.null(.flood$actions)) flood_reset()
  .flood
}

#' Reset the decision queue and activity feed
#' @export
flood_reset <- function() {
  m <- flood_model()
  rec <- flood_recommendation()
  sim <- m$sim
  as_of <- sim$dates[length(sim$dates)]
  stamp <- function(days_ago, hm) format(as.POSIXct(paste(as_of - days_ago, hm), tz = "UTC"),
                                         "%Y-%m-%dT%H:%M:%SZ")
  r2 <- sapply(m$fits, function(f) f$crm$r_squared)
  down <- which(sim$inj_rate[, "I-13"] == 0)
  .flood$activity <- list(
    list(time = stamp(length(sim$dates) - max(down), "06:10"), kind = "telemetry",
         text = sprintf("I-13 back on injection after a %d-day shutdown.", length(down[down > 300]))),
    list(time = stamp(1, "05:00"), kind = "model",
         text = sprintf("CRM refit on %d producers: median R\u00b2 %.2f (lowest %s, %.2f).",
                        length(r2), stats::median(r2), names(which.min(r2)), min(r2))),
    list(time = stamp(1, "05:02"), kind = "alert",
         text = sprintf("%s water cut up %.1f pts in 30 days.", rec$producer, rec$wc_slope_30d)),
    list(time = stamp(0, "06:00"), kind = "agent",
         text = sprintf("Recommendation A-001 issued: shift %d%% of %s injection.",
                        rec$best$cut_pct, rec$injector))
  )
  .flood$actions <- list(list(
    id = "A-001", created = stamp(0, "06:00"), status = "pending",
    title = sprintf("Shift %d%% of %s injection to %s", rec$best$cut_pct, rec$injector,
                    paste(rec$receivers, collapse = ", ")),
    detail = sprintf("Defers %s %d%% water-cut crossing by %d days; sector oil %+.0f bopd, water %+.0f bwpd.",
                     rec$producer, round(100 * rec$threshold), rec$best$deferral_days,
                     rec$best$oil_delta_bopd, rec$best$water_delta_bwpd),
    injector = rec$injector, producer = rec$producer, cut_pct = rec$best$cut_pct,
    confidence = rec$crm_r2, decided_by = NULL, decided_at = NULL, reason = NULL
  ))
  .flood$last_scan <- Sys.time()
  invisible(TRUE)
}

now_utc <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

log_activity <- function(kind, text) {
  st <- flood_state()
  st$activity <- c(st$activity, list(list(time = now_utc(), kind = kind, text = text)))
}

# Rows -> list of records for JSON, rounding numbers.
records <- function(df, digits = 1) {
  num <- vapply(df, is.numeric, logical(1))
  df[num] <- lapply(df[num], round, digits)
  df
}

last_mean <- function(x, n = 7, offset = 0) {
  x <- as.matrix(x)
  rows <- seq(nrow(x) - offset - n + 1, nrow(x) - offset)
  colMeans(x[rows, , drop = FALSE])
}

#' Everything the waterflood console draws, in one response
#'
#' @param history_days Days of history in the trend chart.
#' @param horizon_days Forecast horizon.
#' @param threshold Breakthrough water cut (fraction).
#' @export
flood_overview <- function(history_days = 180, horizon_days = 180, threshold = 0.8) {
  m <- flood_model()
  sim <- m$sim
  rec <- flood_recommendation(horizon_days, threshold)
  st <- flood_state()
  n <- length(sim$dates)
  liq <- sim$liquid_rate; wc <- sim$water_cut
  oil <- liq * (1 - wc); wat <- liq * wc

  # KPIs: last 7 days vs the 7 days ending 30 days earlier
  kpi <- function(now, before) list(value = now, previous = before)
  sector_wc <- function(off) sum(last_mean(wat, offset = off)) / sum(last_mean(liq, offset = off))
  kpis <- list(
    oil_bopd = kpi(sum(last_mean(oil)), sum(last_mean(oil, offset = 30))),
    water_cut_pct = kpi(100 * sector_wc(0), 100 * sector_wc(30)),
    injection_bwpd = kpi(sum(last_mean(sim$inj_rate)), sum(last_mean(sim$inj_rate, offset = 30))),
    bhp_psi = kpi(mean(last_mean(sim$bhp)), mean(last_mean(sim$bhp, offset = 30)))
  )

  # Trend: sector oil and water cut, history then forecast (baseline and,
  # when there is one, the recommended plan)
  h <- seq(max(1, n - history_days + 1), n)
  hist <- data.frame(date = format(sim$dates[h]), oil = rowSums(oil[h, ]),
                     wc = 100 * rowSums(wat[h, ]) / rowSums(liq[h, ]))
  fdates <- format(sim$dates[n] + seq_len(horizon_days))
  base <- rec$baseline
  fc <- data.frame(date = fdates, oil_base = rowSums(base$oil),
                   wc_base = 100 * rowSums(base$water) / rowSums(base$liquid))
  if (!is.null(rec$forecast)) {
    fc$oil_plan <- rowSums(rec$forecast$oil)
    fc$wc_plan <- 100 * rowSums(rec$forecast$water) / rowSums(rec$forecast$liquid)
  }

  # Target producer water cut: observed, fitted, and both forecasts
  target <- NULL
  if (rec$type != "none") {
    p <- rec$producer
    target <- list(
      producer = p,
      history = records(data.frame(date = format(sim$dates[h]), observed = 100 * wc[h, p],
                                   fitted = 100 * m$fits[[p]]$wc$fitted[h])),
      forecast = records(data.frame(date = fdates, baseline = 100 * base$water_cut[, p],
                                    plan = 100 * rec$forecast$water_cut[, p]))
    )
  }

  # Wells: positions, latest rates, status
  action <- st$actions[[1]]
  prod <- sim$producers
  prod$type <- "producer"
  prod$oil_bopd <- last_mean(oil); prod$liquid_bpd <- last_mean(liq)
  prod$water_cut_pct <- 100 * last_mean(wc); prod$bhp_psi <- last_mean(sim$bhp)
  prod$crm_r2 <- sapply(m$fits, function(f) f$crm$r_squared)
  prod$status <- ifelse(prod$water_cut_pct >= 100 * threshold, "High water cut",
                 ifelse(rec$type != "none" & prod$well_id == (rec$producer %||% ""), "Watch", "Active"))
  inj <- sim$injectors
  inj$type <- "injector"
  inj$injection_bwpd <- last_mean(sim$inj_rate)
  inj$status <- ifelse(inj$injection_bwpd < 1, "Shut-in", "Active")
  if (!is.null(action)) {
    under <- inj$well_id == action$injector
    inj$status[under] <- switch(action$status, pending = "Pending decision",
                                endorsed = "Adaptive control", overridden = "Active")
  }

  list(
    sector = list(name = "Sector N-7", area = "North block", as_of = format(sim$dates[n]),
                  n_injectors = nrow(inj), n_producers = nrow(prod), simulated = TRUE),
    kpis = kpis,
    trend = list(history = records(hist), forecast = records(fc)),
    target = target,
    producers = records(prod, 2), injectors = records(inj, 0),
    map = pressure_map(sim, m),
    connectivity = list(
      injectors = inj$well_id, producers = prod$well_id,
      matrix = round(sapply(m$fits, function(f) unname(f$crm$f)), 3),  # injectors x producers
      tau = round(sapply(m$fits, function(f) f$crm$tau), 1),
      r2 = round(prod$crm_r2, 3)
    ),
    recommendation = summarize_rec(rec)
  )
}

`%||%` <- function(a, b) if (is.null(a)) b else a

summarize_rec <- function(rec) {
  if (rec$type == "none") return(list(type = "none", text = rec$text))
  b <- rec$best
  list(
    type = rec$type, producer = rec$producer, injector = rec$injector,
    receivers = rec$receivers, threshold_pct = round(100 * rec$threshold),
    horizon_days = rec$horizon_days, feasible = rec$any_feasible,
    connectivity = round(rec$connectivity, 3), share_pct = round(100 * rec$share),
    tau_days = round(rec$tau, 1), crm_r2 = round(rec$crm_r2, 3), wc_r2 = round(rec$wc_r2, 3),
    wc_now_pct = round(100 * rec$wc_now, 1), wc_slope_30d = round(rec$wc_slope_30d, 1),
    baseline_crossing_day = rec$baseline_crossing_day,
    cut_pct = b$cut_pct, moved_bwpd = round(b$moved_bwpd), deferral_days = b$deferral_days,
    deferral_open = b$deferral_open, oil_delta_bopd = round(b$oil_delta_bopd, 1),
    oil_delta_pct = round(b$oil_delta_pct, 2), water_delta_bwpd = round(b$water_delta_bwpd),
    options = lapply(rec$options, function(o) {
      list(cut_pct = o$cut_pct, deferral_days = o$deferral_days, deferral_open = o$deferral_open,
           oil_delta_bopd = round(o$oil_delta_bopd, 1), oil_delta_pct = round(o$oil_delta_pct, 2),
           water_delta_bwpd = round(o$water_delta_bwpd), max_increase_pct = round(o$max_increase_pct, 1),
           feasible = o$feasible)
    }),
    message = agent_message(rec)
  )
}

# Schematic pressure field: superposition of log-distance sources
# (injectors) and sinks (producers) at their latest rates, rescaled to a
# plausible psi range. It is for orientation on the map, not a simulation.
pressure_map <- function(sim, m, n = 70, size = 2000) {
  g <- seq(0, size, length.out = n)
  wells <- rbind(
    data.frame(x = sim$injectors$x, y = sim$injectors$y, q = last_mean(sim$inj_rate)),
    data.frame(x = sim$producers$x, y = sim$producers$y, q = -last_mean(sim$liquid_rate))
  )
  z <- outer(g, g, function(x, y) {
    out <- 0
    for (k in seq_len(nrow(wells))) {
      r <- pmax(60, sqrt((x - wells$x[k])^2 + (y - wells$y[k])^2))
      out <- out - wells$q[k] * log(r / size)
    }
    out
  })
  z <- 2300 + (z - min(z)) / (max(z) - min(z)) * (4100 - 2300)
  levels <- seq(2400, 4000, by = 200)
  lines <- grDevices::contourLines(g, g, z, levels = levels)
  list(size = size, levels = levels,
       contours = lapply(lines, function(l) list(level = l$level,
                                                 points = round(cbind(l$x, l$y)))))
}

# The agent's opening message for a recommendation.
agent_message <- function(rec) {
  b <- rec$best
  thr <- round(100 * rec$threshold)
  when <- if (b$deferral_open) sprintf("beyond the %d-day horizon (at least %d days later)", rec$horizon_days, b$deferral_days)
          else sprintf("by %d days (day %d instead of day %d)", b$deferral_days, b$crossing_day, rec$baseline_crossing_day)
  if (!rec$any_feasible) {
    return(sprintf(paste(
      "%s is forecast to reach %d%% water cut in %d days. %s is its best-connected injector",
      "(%d%% of its support), but no injection shift I tested stays within the limits",
      "(oil loss at most 0.5%%, no injector raised more than %d%%). I suggest watching it, not acting."),
      rec$producer, thr, rec$baseline_crossing_day, rec$injector, round(100 * rec$share), round(rec$max_increase_pct)))
  }
  sprintf(paste(
    "%s water cut is %.0f%% and rising %.1f pts a month; at current rates it crosses %d%% in %d days.",
    "The CRM fit attributes %d%% of its injection support to %s.",
    "I recommend moving %d%% of %s's water (%s bwpd) to %s. That defers the crossing %s,",
    "with sector oil %+.0f bopd (%+.1f%%) and produced water %+.0f bwpd over the horizon."),
    rec$producer, 100 * rec$wc_now, rec$wc_slope_30d, thr, rec$baseline_crossing_day,
    round(100 * rec$share), rec$injector,
    b$cut_pct, rec$injector, format(round(b$moved_bwpd), big.mark = ","),
    paste(rec$receivers, collapse = ", "), when,
    b$oil_delta_bopd, b$oil_delta_pct, b$water_delta_bwpd)
}

#' Answer a question about the current recommendation
#'
#' Intent matching over computed facts. LLM SEAM: to use a language model,
#' send the question plus `summarize_rec()` (as JSON) and the well table
#' as context, and ask it to answer only from those numbers.
#'
#' @param question Free text.
#' @inheritParams flood_overview
#' @export
flood_ask <- function(question, horizon_days = 180, threshold = 0.8) {
  rec <- flood_recommendation(horizon_days, threshold)
  m <- flood_model()
  q <- tolower(question)
  has <- function(...) any(vapply(c(...), grepl, logical(1), x = q, fixed = TRUE))
  well <- regmatches(toupper(question), regexpr("[IP]-?[0-9]{2}", toupper(question)))
  if (length(well)) well <- sub("^([IP])-?", "\\1-", well)

  text <- if (rec$type == "none") {
    rec$text
  } else if (has("why", "reason", "evidence", "how do you know")) {
    f <- m$fits[[rec$producer]]$crm$f
    sprintf(paste("Three numbers: %s water cut rose %.1f pts in the last 30 days; the CRM fit (R\u00b2 %.2f)",
                  "gives %s a connectivity of %.2f to it, %d%% of its total support (next: %s); and the logistic",
                  "water-cut fit (R\u00b2 %.2f) puts the %d%% crossing %d days out if nothing changes."),
            rec$producer, rec$wc_slope_30d, rec$crm_r2, rec$injector, rec$connectivity, round(100 * rec$share),
            paste(sprintf("%s %.2f", names(sort(f, decreasing = TRUE))[2:3], sort(f, decreasing = TRUE)[2:3]), collapse = ", "),
            rec$wc_r2, round(100 * rec$threshold), rec$baseline_crossing_day)
  } else if (length(well) && well %in% names(m$fits)) {
    ft <- m$fits[[well]]
    top <- sort(ft$crm$f, decreasing = TRUE)[1:2]
    sprintf("%s: water cut %.0f%%, liquid %s bpd. CRM fit R\u00b2 %.2f, time constant %.0f days. Main supports: %s (%.2f) and %s (%.2f).",
            well, 100 * utils::tail(m$sim$water_cut[, well], 1),
            format(round(utils::tail(m$sim$liquid_rate[, well], 1)), big.mark = ","),
            ft$crm$r_squared, ft$crm$tau, names(top)[1], top[1], names(top)[2], top[2])
  } else if (length(well) && well %in% m$sim$injectors$well_id) {
    f <- sapply(m$fits, function(ft) ft$crm$f[[well]])
    top <- sort(f, decreasing = TRUE)[1:3]
    sprintf("%s injects %s bwpd. Fitted connectivities, strongest first: %s.",
            well, format(round(utils::tail(m$sim$inj_rate[, well], 1)), big.mark = ","),
            paste(sprintf("%s %.2f", names(top), top), collapse = ", "))
  } else if (has("alternative", "option", "other", "more", "less", "%")) {
    rows <- vapply(rec$options, function(o) sprintf("%d%%: %s, oil %+.1f%%, water %+.0f bwpd%s",
      o$cut_pct, if (o$deferral_open) sprintf("\u2265%d days", o$deferral_days) else sprintf("%d days", o$deferral_days),
      o$oil_delta_pct, o$water_delta_bwpd, if (o$feasible) "" else " (outside limits)"), "")
    paste0("Shifts of ", rec$injector, " water I tested (deferral, sector oil, water): ",
           paste(rows, collapse = "; "), ".")
  } else if (has("nothing", "baseline", "do not", "don't", "ignore", "risk")) {
    base <- rec$baseline
    sprintf("With no change, %s reaches %d%% water cut on day %d and %.0f%% by day %d. Sector oil averages %s bopd over the horizon.",
            rec$producer, round(100 * rec$threshold), rec$baseline_crossing_day,
            100 * utils::tail(base$water_cut[, rec$producer], 1), rec$horizon_days,
            format(round(mean(rowSums(base$oil))), big.mark = ","))
  } else if (has("oil", "production", "loss", "gain", "impact", "water")) {
    sprintf("Over %d days the plan changes sector oil by %+.0f bopd (%+.2f%%) and produced water by %+.0f bwpd. Total injection is unchanged; the water goes to %s.",
            rec$horizon_days, rec$best$oil_delta_bopd, rec$best$oil_delta_pct, rec$best$water_delta_bwpd,
            paste(rec$receivers, collapse = ", "))
  } else if (has("model", "physics", "crm", "how", "method")) {
    paste("Liquid rate per producer follows a capacitance-resistance model: injection reaches it through a",
          "first-order filter (time constant tau) weighted by connectivities fitted by least squares.",
          "Water cut follows a logistic curve in cumulative connected injection. Both are rolled forward",
          "with each injection plan; breakthrough is the first day the forecast crosses the threshold.")
  } else {
    sprintf("I can explain the recommendation (\"why %s?\"), compare alternatives, show the do-nothing case, the oil impact, or summarize a well (e.g. \"P-03\").",
            rec$injector)
  }
  list(role = "agent", text = text, time = now_utc(),
       confidence = if (rec$type == "none") NULL else round(rec$crm_r2, 2))
}

#' Endorse or override an action
#'
#' @param id Action id.
#' @param decision "endorse" or "override".
#' @param user Who decided (from Connect's credentials header).
#' @param reason Required for overrides.
#' @export
flood_decide <- function(id, decision, user, reason = "") {
  st <- flood_state()
  k <- which(vapply(st$actions, `[[`, "", "id") == id)
  if (!length(k)) stop("Unknown action: ", id)
  if (st$actions[[k]]$status != "pending") stop("Action ", id, " is already ", st$actions[[k]]$status)
  if (decision == "override" && !nzchar(trimws(reason))) stop("An override needs a reason")
  a <- st$actions[[k]]
  a$status <- if (decision == "endorse") "endorsed" else "overridden"
  a$decided_by <- user; a$decided_at <- now_utc()
  a$reason <- if (nzchar(reason)) reason else NULL
  st$actions[[k]] <- a
  log_activity("decision", if (decision == "endorse")
    sprintf("%s endorsed %s. %s moved to adaptive control.", user, id, a$injector)
    else sprintf("%s overrode %s: %s", user, id, reason))
  a
}

#' Actions and activity, newest activity first
#'
#' Also appends a telemetry heartbeat at most once a minute so the feed
#' shows it is live (the page polls this endpoint).
#' @export
flood_feed <- function() {
  st <- flood_state()
  if (difftime(Sys.time(), st$last_scan, units = "secs") > 60) {
    st$last_scan <- Sys.time()
    sim <- flood_model()$sim
    log_activity("telemetry", sprintf("Telemetry scan: %d wells reporting, no alarms.",
                                      nrow(sim$injectors) + nrow(sim$producers)))
  }
  list(actions = st$actions, activity = rev(st$activity))
}
