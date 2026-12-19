import { useEffect, useMemo, useRef, useState } from "react";
import {
  ResponsiveContainer, ComposedChart, Line, Area, XAxis, YAxis, CartesianGrid, Tooltip, ReferenceLine, ReferenceDot,
} from "recharts";
import { postJson } from "../api.js";
import { fmt } from "../format.js";
import { FL, tooltipStyle } from "./theme.js";

const SUGGESTIONS = (rec) => rec.type === "none"
  ? ["What if we do nothing?", "Explain the model", "P-07"]
  : [`Why ${rec.injector}?`, "Show alternatives", "What if we do nothing?", "Impact on oil", rec.producer];

const clock = (iso) => new Date(iso).toLocaleTimeString("en-US", { hour: "2-digit", minute: "2-digit" });

// The "agentic interaction" card: the agent's recommendation, its evidence
// (forecast chart, connectivity grid, model details) and a chat box.
// The agent is a rule-based R function (flood_ask), not an LLM.
//
// `ask` is how a question reaches R. The default POSTs to plumber and gets
// the whole answer back; the shinyreact example passes its own function,
// which streams the answer over Shiny's websocket and calls onChunk(text)
// as pieces arrive.
const postAsk = (question, params) => postJson("/flood/ask", { question, ...params });

export default function AgentPanel({ data, params, ask = postAsk, tag = "Rule-based agent · simulated data" }) {
  const rec = data.recommendation;
  const [messages, setMessages] = useState([]);
  const [draft, setDraft] = useState("");
  const [busy, setBusy] = useState(false);
  const [showModel, setShowModel] = useState(false);
  const endRef = useRef(null);

  // A new recommendation (filters changed) restarts the conversation.
  useEffect(() => {
    setMessages([{
      role: "agent", text: rec.message ?? rec.text, time: new Date().toISOString(),
      confidence: rec.crm_r2, opening: true,
    }]);
  }, [rec.message, rec.text]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => { endRef.current?.scrollIntoView({ block: "nearest" }); }, [messages]);

  async function submit(question) {
    const q = question.trim();
    if (!q || busy) return;
    setDraft("");
    setMessages((m) => [...m, { role: "user", text: q, time: new Date().toISOString() }]);
    setBusy(true);
    const t0 = new Date().toISOString();
    const onChunk = (text) => setMessages((m) => {
      const last = m[m.length - 1];
      const partial = { role: "agent", text, time: t0, streaming: true };
      return last?.streaming ? [...m.slice(0, -1), partial] : [...m, partial];
    });
    try {
      const answer = await ask(q, params, onChunk);
      setMessages((m) => [...m.filter((x) => !x.streaming), answer]);
    } catch (e) {
      setMessages((m) => [...m.filter((x) => !x.streaming), { role: "agent", text: `Could not reach R: ${e.message}`, time: new Date().toISOString() }]);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="glass fl-agent">
      <div className="glass-head">
        <h2>Agentic interaction</h2>
        <span className="fl-tag" title="Answers come from R rules over the fitted model, not from a language model">
          {tag}
        </span>
      </div>

      <div className="fl-thread">
        {messages.map((m, k) => (
          <div key={k} className={`fl-msg ${m.role}`}>
            {m.role === "agent" && <div className="fl-avatar" aria-hidden="true">◈</div>}
            <div className="fl-bubble">
              <p>{m.text}</p>
              <div className="fl-meta">
                {clock(m.time)}
                {m.confidence != null && <> · model fit R² {fmt(m.confidence, 2)}</>}
                {m.opening && rec.type !== "none" && <> · horizon {rec.horizon_days} d</>}
              </div>
              {m.opening && rec.type !== "none" && (
                <>
                  <Evidence data={data} />
                  <button type="button" className="fl-expander" aria-expanded={showModel}
                          onClick={() => setShowModel((s) => !s)}>
                    {showModel ? "▾" : "▸"} View model details and alternatives
                  </button>
                  {showModel && <ModelDetails rec={rec} />}
                </>
              )}
            </div>
          </div>
        ))}
        {busy && !messages[messages.length - 1]?.streaming && <div className="fl-msg agent"><div className="fl-avatar">◈</div><div className="fl-bubble typing"><span /><span /><span /></div></div>}
        <div ref={endRef} />
      </div>

      <div className="fl-suggest">
        {SUGGESTIONS(rec).map((s) => (
          <button key={s} type="button" className="fl-suggestion" onClick={() => submit(s)} disabled={busy}>{s}</button>
        ))}
      </div>
      <form className="fl-input" onSubmit={(e) => { e.preventDefault(); submit(draft); }}>
        <input value={draft} onChange={(e) => setDraft(e.target.value)} maxLength={500}
               placeholder="Ask about the recommendation, a well (e.g. P-03), alternatives…" aria-label="Message the agent" />
        <button type="submit" disabled={busy || !draft.trim()}>Send</button>
      </form>
    </div>
  );
}

function Evidence({ data }) {
  const rec = data.recommendation;
  return (
    <div className="fl-evidence">
      <div className="fl-ev-title">Breakthrough forecast · {rec.producer} water cut</div>
      <BreakthroughChart target={data.target} rec={rec} asOf={data.sector.as_of} />
      <div className="fl-ev-title">Inter-well connectivity (fitted CRM gains)</div>
      <ConnectivityGrid cx={data.connectivity} rec={rec} />
    </div>
  );
}

function BreakthroughChart({ target, rec, asOf }) {
  const rows = useMemo(() => {
    const hist = target.history.map((r) => ({ date: r.date, observed: r.observed, fitted: r.fitted }));
    const last = hist[hist.length - 1];
    const start = { ...last, baseline: last.fitted, plan: last.fitted, band: [last.fitted, last.fitted] };
    const fc = target.forecast.map((r) => ({ ...r, band: [r.plan, r.baseline] }));
    return [...hist.slice(0, -1), start, ...fc];
  }, [target]);

  const thr = rec.threshold_pct;
  // Zoom the y axis to the data so the gap between scenarios is visible.
  const lowest = Math.min(...target.history.map((r) => r.fitted));
  const yMin = Math.max(0, Math.floor((lowest - 5) / 20) * 20);
  const yTicks = Array.from({ length: (100 - yMin) / 20 + 1 }, (_, k) => yMin + 20 * k);
  const crossBase = target.forecast.find((r) => r.baseline >= thr);
  const crossPlan = target.forecast.find((r) => r.plan >= thr);
  const tick = { fill: FL.axis, fontSize: 11 };
  return (
    <>
      <ResponsiveContainer width="100%" height={190}>
        <ComposedChart data={rows} margin={{ top: 10, right: 12, bottom: 0, left: 0 }}>
          <defs>
            <linearGradient id="flBand" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor={FL.plan} stopOpacity={0.45} />
              <stop offset="100%" stopColor={FL.plan} stopOpacity={0.08} />
            </linearGradient>
          </defs>
          <CartesianGrid stroke={FL.grid} vertical={false} />
          <XAxis dataKey="date" tick={tick} minTickGap={60} axisLine={{ stroke: FL.grid }} tickLine={false}
                 tickFormatter={(d) => new Date(d + "T00:00:00").toLocaleDateString("en-US", { month: "short", year: "2-digit" })} />
          <YAxis tick={tick} width={40} axisLine={false} tickLine={false} domain={[yMin, 100]} ticks={yTicks} unit="%" allowDataOverflow />
          <Tooltip {...tooltipStyle}
                   formatter={(v, name) => (Array.isArray(v) ? [`${fmt(v[1] - v[0], 1)} pts`, "Gap"] : [`${fmt(v, 1)}%`, name])} />
          <ReferenceLine y={thr} stroke={FL.action} strokeDasharray="4 4"
                         label={{ value: `${thr}% breakthrough`, fill: FL.action, fontSize: 10, position: "insideTopLeft" }} />
          <ReferenceLine x={asOf} stroke="rgba(255,255,255,.35)" strokeDasharray="2 4" />
          {crossBase && <ReferenceDot x={crossBase.date} y={thr} r={4} fill={FL.baseline} stroke="#0b1020" />}
          {crossPlan && <ReferenceDot x={crossPlan.date} y={thr} r={5} fill={FL.plan} stroke="#0b1020" />}
          <Area dataKey="band" name="Gap" stroke="none" fill="url(#flBand)" isAnimationActive={false} />
          <Line dataKey="observed" name="Observed" stroke={FL.water} strokeOpacity={0.55} dot={false} strokeWidth={1} isAnimationActive={false} />
          <Line dataKey="fitted" name="Fitted" stroke={FL.water} dot={false} strokeWidth={2} isAnimationActive={false} />
          <Line dataKey="baseline" name="Do nothing" stroke={FL.baseline} strokeDasharray="5 4" dot={false} strokeWidth={2} isAnimationActive={false} />
          <Line dataKey="plan" name="Recommended plan" stroke={FL.plan} dot={false} strokeWidth={2.4} isAnimationActive={false} />
        </ComposedChart>
      </ResponsiveContainer>
      <div className="fl-legend">
        <span><i className="fl-sw" style={{ background: FL.water }} /> Observed / fitted</span>
        <span><i className="fl-sw dashed" style={{ borderColor: FL.baseline }} /> Do nothing</span>
        <span><i className="fl-sw" style={{ background: FL.plan }} /> Recommended plan</span>
        <span className="fl-stat">
          Crossing deferred <b>{rec.deferral_open ? "≥ " : ""}{rec.deferral_days} days</b>
        </span>
      </div>
    </>
  );
}

function ConnectivityGrid({ cx, rec }) {
  const max = Math.max(...cx.matrix.flat());
  return (
    <div className="fl-cx" style={{ gridTemplateColumns: `48px repeat(${cx.producers.length}, 1fr)` }}
         role="table" aria-label="Connectivity matrix, injectors by producers">
      <span />
      {cx.producers.map((p) => <span key={p} className="fl-cx-h" role="columnheader">{p}</span>)}
      {cx.injectors.map((i, r) => [
        <span key={i} className="fl-cx-h row" role="rowheader">{i}</span>,
        ...cx.producers.map((p, c) => {
          const f = cx.matrix[r][c];
          const hot = rec.injector === i && rec.producer === p;
          return (
            <span key={`${i}${p}`} role="cell" title={`${i} → ${p}: ${fmt(f, 2)}`}
                  className={`fl-cx-cell ${hot ? "hot" : ""} ${f / max > 0.55 ? "dark" : ""}`}
                  style={{ background: `rgba(51,140,237,${0.06 + 0.9 * (f / max)})` }}>
              {f >= 0.005 ? fmt(f, 2).replace(/^0/, "") : "·"}
            </span>
          );
        }),
      ])}
    </div>
  );
}

function ModelDetails({ rec }) {
  return (
    <div className="fl-model">
      <p>
        <b>Liquid rate (CRM):</b> q<sub>t</sub> = a·q<sub>t−1</sub> + (1−a)·Σ f<sub>i</sub>·I<sub>i,t</sub>,
        a = e<sup>−1/τ</sup>. For {rec.producer}: τ = {fmt(rec.tau_days, 1)} d, R² = {fmt(rec.crm_r2, 2)},
        f({rec.injector}) = {fmt(rec.connectivity, 2)} ({rec.share_pct}% of its support).
      </p>
      <p>
        <b>Water cut:</b> logistic in cumulative connected injection, R² = {fmt(rec.wc_r2, 2)}.
        Today {fmt(rec.wc_now_pct, 1)}%, +{fmt(rec.wc_slope_30d, 1)} pts in 30 days.
      </p>
      <p>
        <b>Scenarios:</b> move a share of {rec.injector}'s water to {rec.receivers.join(", ")} (total injection unchanged).
        Limits: sector oil loss ≤ 0.5%, no injector raised by more than 25%.
      </p>
      <table className="fl-table">
        <thead>
          <tr><th>Shift</th><th>Deferral</th><th>Oil, bopd</th><th>Water, bwpd</th><th>Max raise</th><th /></tr>
        </thead>
        <tbody>
          {rec.options.map((o) => (
            <tr key={o.cut_pct} className={o.cut_pct === rec.cut_pct ? "pick" : ""}>
              <td>{o.cut_pct}%</td>
              <td>{o.deferral_open ? "≥ " : ""}{o.deferral_days} d</td>
              <td>{o.oil_delta_bopd > 0 ? "+" : ""}{fmt(o.oil_delta_bopd)} ({o.oil_delta_pct > 0 ? "+" : ""}{fmt(o.oil_delta_pct, 1)}%)</td>
              <td>{o.water_delta_bwpd > 0 ? "+" : ""}{fmt(o.water_delta_bwpd)}</td>
              <td>+{fmt(o.max_increase_pct, 0)}%</td>
              <td>{o.cut_pct === rec.cut_pct ? "◀ picked" : o.feasible ? "" : "outside limits"}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
