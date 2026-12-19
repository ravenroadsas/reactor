import { useCallback, useMemo, useRef, useState } from "react";
// The same components as the plumber version (frontend/src/flood).
import FilterChips from "../../../frontend/src/flood/FilterChips.jsx";
import SectorMap from "../../../frontend/src/flood/SectorMap.jsx";
import FloodKpis from "../../../frontend/src/flood/FloodKpis.jsx";
import TrendChart from "../../../frontend/src/flood/TrendChart.jsx";
import WellList from "../../../frontend/src/flood/WellList.jsx";
import AgentPanel from "../../../frontend/src/flood/AgentPanel.jsx";
import DecisionPanel from "../../../frontend/src/flood/DecisionPanel.jsx";
import "../../../frontend/src/flood/flood.css";

// What changes from FloodPage.jsx is only how data moves:
//
//   plumber version                  shinyreact version
//   useApi("/flood/overview", p)     useShinyInput("horizon_days", 180) ... +
//                                    useShinyOutputValue("overview")
//   usePoll("/flood/feed", 10 s)     useShinyOutputValue("feed")  (R pushes it)
//   POST /flood/ask -> one answer    input "ask" -> R streams "chat_chunk"
//                                    messages, then "chat_done"
//   POST /flood/actions/...          input "decide" -> "decide_result" message
const {
  useShinyInput, useSetShinyInput, useShinyOutputValue, useShinyOutputStatus,
  useShinyOutputError, useShinyMessageHandler, useShinyInitialized,
} = window.shinyreact;

// A request/response over Shiny: send an event input carrying a nonce, and
// resolve when R sends a message back with the same nonce.
function useRequests() {
  const pending = useRef(new Map());
  const start = (nonce, handlers) => new Promise((resolve, reject) => {
    pending.current.set(nonce, { ...handlers, resolve, reject });
  });
  const get = (nonce) => pending.current.get(nonce);
  const finish = (nonce) => pending.current.delete(nonce);
  return { start, get, finish };
}

let seq = 0;
const nonce = () => `${Date.now()}-${++seq}`;
const event = { debounceMs: 0, priority: "event" };

export default function FloodApp() {
  const initialized = useShinyInitialized();

  // Inputs. debounceMs 0 so they reach R before the first "ask" event.
  const [historyDays, setHistoryDays] = useShinyInput("history_days", 180, { debounceMs: 0 });
  const [horizonDays, setHorizonDays] = useShinyInput("horizon_days", 180, { debounceMs: 0 });
  const [threshold, setThreshold] = useShinyInput("threshold", 0.8, { debounceMs: 0 });
  const sendAsk = useSetShinyInput("ask", null, event);
  const sendDecide = useSetShinyInput("decide", null, event);

  // Outputs (reactive_output() in app.R).
  const data = useShinyOutputValue("overview");
  const status = useShinyOutputStatus("overview");
  const error = useShinyOutputError("overview");
  const feed = useShinyOutputValue("feed");
  const user = useShinyOutputValue("user", "…");

  const [wellType, setWellType] = useState("all");
  const [selected, setSelected] = useState(null);
  const [toasts, setToasts] = useState([]);
  const req = useRequests();

  // Streamed answers: R sends the text so far, piece by piece.
  useShinyMessageHandler("chat_chunk", ({ nonce: n, text }) => {
    const r = req.get(n);
    if (r) { r.text = (r.text ?? "") + text; r.onChunk(r.text); }
  });
  useShinyMessageHandler("chat_done", ({ nonce: n, message }) => {
    req.get(n)?.resolve(message);
    req.finish(n);
  });
  useShinyMessageHandler("decide_result", ({ nonce: n, error: err }) => {
    const r = req.get(n);
    if (!r) return;
    err ? r.reject(new Error(err)) : r.resolve();
    req.finish(n);
  });
  // Decisions made in any other browser session.
  useShinyMessageHandler("toast", ({ text }) => {
    const id = nonce();
    setToasts((t) => [...t, { id, text }]);
    setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), 6000);
  });

  const params = { history_days: historyDays, horizon_days: horizonDays, threshold };

  const ask = useCallback((question, p, onChunk) => {
    const n = nonce();
    const done = req.start(n, { onChunk });
    sendAsk({ nonce: n, question, ...p });
    return done;
  }, [sendAsk]); // eslint-disable-line react-hooks/exhaustive-deps

  const decide = useCallback((id, decision, reason) => {
    const n = nonce();
    const done = req.start(n, {});
    sendDecide({ nonce: n, id, decision, reason });
    return done;
  }, [sendDecide]); // eslint-disable-line react-hooks/exhaustive-deps

  const wells = useMemo(() => {
    if (!data) return [];
    const all = [...data.injectors, ...data.producers];
    return wellType === "all" ? all : all.filter((w) => w.type === wellType);
  }, [data, wellType]);

  if (!initialized) return null;

  const initials = user.split(/[\s._-]+/).map((s) => s[0]).join("").slice(0, 2).toUpperCase();
  const pending = feed?.actions?.filter((a) => a.status === "pending").length ?? 0;

  return (
    <div className="flood">
      <header className="fl-header">
        <div className="fl-brand">
          <div className="fl-logo" aria-hidden="true"><span /></div>
          <div>
            <div className="fl-title">Adaptive waterflood surveillance <em>//</em> {data?.sector.name ?? "…"}</div>
            <div className="fl-sub">
              React UI · Shiny server via shinyreact · simulated data · as of {data?.sector.as_of ?? "…"}
            </div>
          </div>
        </div>
        <div className="fl-header-right">
          <span className={`fl-pill ${error ? "bad" : "ok"}`}>
            <i /> {error ? "R error" : `Agent online · ${pending} pending`}
          </span>
          <span className="fl-user" title="Shiny's session$user (set by Posit Connect)">
            <b>{initials}</b> {user}
          </span>
        </div>
      </header>

      <FilterChips
        chips={[
          { label: "Asset", value: "N-7", options: [{ value: "N-7", label: "Sector N-7" }], onChange: () => {} },
          { label: "Horizon", value: horizonDays, onChange: setHorizonDays,
            options: [90, 180, 365].map((d) => ({ value: d, label: `${d} days` })) },
          { label: "History", value: historyDays, onChange: setHistoryDays,
            options: [90, 180, 365, 540].map((d) => ({ value: d, label: d === 540 ? "18 months" : `${d} days` })) },
          { label: "Breakthrough at", value: threshold, onChange: setThreshold,
            options: [0.7, 0.8, 0.9].map((t) => ({ value: t, label: `${Math.round(t * 100)}% WC` })) },
          { label: "Wells", value: wellType, onChange: setWellType,
            options: [{ value: "all", label: "All" }, { value: "producer", label: "Producers" }, { value: "injector", label: "Injectors" }] },
        ]}
        busy={status === "recalculating"}
      />

      {error && <div className="fl-error">⚠ {error.message}</div>}
      {!data && !error && <div className="fl-loading">Fitting the model in R…</div>}

      {data && (
        <main className={`fl-grid ${status === "recalculating" ? "recalculating" : ""}`}>
          <section className="fl-col">
            <div className="glass">
              <div className="glass-head">
                <h2>Sector map</h2>
                <span className="muted">Schematic pressure contours · psi</span>
              </div>
              <SectorMap data={data} wellType={wellType} selected={selected} onSelect={setSelected} />
            </div>
            <FloodKpis kpis={data.kpis} />
            <div className="glass">
              <div className="glass-head">
                <h2>Production rate &amp; water cut trend</h2>
                <span className="muted">Sector total · forecast dashed</span>
              </div>
              <TrendChart trend={data.trend} asOf={data.sector.as_of} hasPlan={data.recommendation.type !== "none"} />
            </div>
            <div className="glass">
              <div className="glass-head">
                <h2>Wells</h2>
                <span className="muted">{wells.length} shown · 7-day averages</span>
              </div>
              <WellList wells={wells} selected={selected} onSelect={setSelected} />
            </div>
          </section>

          <section className="fl-col">
            <AgentPanel data={data} params={params} ask={ask} tag={data.agent_tag} />
          </section>

          <section className="fl-col">
            <DecisionPanel feed={feed} onDecide={decide} live="pushed by Shiny" />
          </section>
        </main>
      )}

      <div className="fl-toasts" aria-live="polite">
        {toasts.map((t) => <div key={t.id} className="fl-toast">{t.text}</div>)}
      </div>
    </div>
  );
}
