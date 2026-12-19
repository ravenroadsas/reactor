import { useState } from "react";
import { fmt } from "../format.js";

const KIND = {
  agent: { icon: "◈", label: "Agent" },
  alert: { icon: "▲", label: "Alert" },
  model: { icon: "∿", label: "Model" },
  telemetry: { icon: "⌁", label: "Telemetry" },
  decision: { icon: "✓", label: "Decision" },
};

function ago(iso) {
  const s = (Date.now() - new Date(iso).getTime()) / 1000;
  if (s < 60) return "just now";
  if (s < 3600) return `${Math.floor(s / 60)} min ago`;
  if (s < 86400) return `${Math.floor(s / 3600)} h ago`;
  return new Date(iso).toLocaleDateString("en-US", { month: "short", day: "numeric" });
}

// Human oversight: every agent action waits here for ENDORSE or OVERRIDE
// (an override needs a reason). The feed below is polled from R.
export default function DecisionPanel({ feed, onDecide, live = "polling 10 s" }) {
  return (
    <>
      <div className="glass">
        <div className="glass-head">
          <h2>Decision notifications &amp; oversight</h2>
        </div>
        {!feed && <div className="muted">Loading…</div>}
        {feed?.actions.map((a) => <ActionCard key={a.id} action={a} onDecide={onDecide} />)}
      </div>
      <div className="glass fl-activity-wrap">
        <div className="glass-head">
          <h2>Real-time activity</h2>
          <span className="fl-live"><i /> {live}</span>
        </div>
        <ol className="fl-activity">
          {feed?.activity.map((e, k) => {
            const kind = KIND[e.kind] ?? KIND.agent;
            return (
              <li key={`${e.time}-${k}`} className={`k-${e.kind}`}>
                <span className="fl-dot" aria-hidden="true">{kind.icon}</span>
                <div>
                  <div className="fl-act-text">{e.text}</div>
                  <div className="fl-meta">{kind.label} · {ago(e.time)}</div>
                </div>
              </li>
            );
          })}
        </ol>
      </div>
    </>
  );
}

function ActionCard({ action: a, onDecide }) {
  const [mode, setMode] = useState(null); // null | "override"
  const [reason, setReason] = useState("");
  const [error, setError] = useState(null);
  const pending = a.status === "pending";

  async function send(decision) {
    setError(null);
    try {
      await onDecide(a.id, decision, decision === "override" ? reason : "");
      setMode(null);
    } catch (e) {
      setError(e.message);
    }
  }

  return (
    <div className={`fl-action ${a.status}`}>
      <div className="fl-action-top">
        <span className="fl-action-id">{a.id}</span>
        <span className={`fl-action-status ${a.status}`}>
          {pending ? "? Awaiting decision" : a.status === "endorsed" ? "✓ Endorsed" : "✕ Overridden"}
        </span>
      </div>
      <div className="fl-action-title">{a.title}</div>
      <div className="fl-action-detail">{a.detail}</div>
      <div className="fl-meta">Model fit R² {fmt(a.confidence, 2)} · issued {new Date(a.created).toLocaleString("en-US", { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" })}</div>

      {pending && mode === null && (
        <div className="fl-action-buttons">
          <button type="button" className="fl-btn endorse" onClick={() => send("endorse")}>Endorse</button>
          <button type="button" className="fl-btn override" onClick={() => setMode("override")}>Override</button>
        </div>
      )}
      {pending && mode === "override" && (
        <div className="fl-override">
          <textarea value={reason} onChange={(e) => setReason(e.target.value)} maxLength={300} rows={2}
                    placeholder="Reason for overriding (required, kept in the audit trail)" aria-label="Override reason" />
          <div className="fl-action-buttons">
            <button type="button" className="fl-btn override" disabled={!reason.trim()} onClick={() => send("override")}>Confirm override</button>
            <button type="button" className="fl-btn ghost" onClick={() => { setMode(null); setReason(""); }}>Cancel</button>
          </div>
        </div>
      )}
      {!pending && (
        <div className="fl-meta decided">
          {a.status === "endorsed" ? "Endorsed" : "Overridden"} by {a.decided_by} · {ago(a.decided_at)}
          {a.reason && <> · “{a.reason}”</>}
        </div>
      )}
      {error && <div className="fl-error small">{error}</div>}
    </div>
  );
}
