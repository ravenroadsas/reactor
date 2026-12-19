import { fmt } from "../format.js";

// 2 x 2 KPI tiles: last 7 days vs the 7 days ending 30 days earlier.
// `good` says which direction is favourable, so the delta can be marked
// with an icon and colour (never colour alone).
const DEFS = [
  { key: "oil_bopd", label: "Total oil production", unit: "bopd", digits: 0, good: "up", delta: "pct" },
  { key: "water_cut_pct", label: "Water cut", unit: "%", digits: 1, good: "down", delta: "pts" },
  { key: "injection_bwpd", label: "Injection", unit: "kbwd", digits: 1, scale: 1e-3, good: null, delta: "pct" },
  { key: "bhp_psi", label: "Avg producer BHP", unit: "psi", digits: 0, good: null, delta: "abs" },
];

export default function FloodKpis({ kpis }) {
  return (
    <div className="fl-kpis">
      {DEFS.map((d) => {
        const { value, previous } = kpis[d.key];
        const s = d.scale ?? 1;
        const diff = value - previous;
        const shown = d.delta === "pct" ? (100 * diff) / previous : diff;
        const unit = d.delta === "pct" ? "%" : d.delta === "pts" ? " pts" : ` ${d.unit}`;
        const dir = diff > 0 ? "up" : diff < 0 ? "down" : "flat";
        const tone = !d.good || dir === "flat" ? "neutral" : dir === d.good ? "good" : "bad";
        return (
          <div key={d.key} className="glass fl-kpi">
            <div className="fl-kpi-label">{d.label}</div>
            <div className="fl-kpi-value">
              {fmt(value * s, d.digits)}<small>{d.unit}</small>
            </div>
            <div className={`fl-kpi-delta ${tone}`}>
              <span aria-hidden="true">{dir === "up" ? "▲" : dir === "down" ? "▼" : "■"}</span>
              {shown > 0 ? "+" : ""}{fmt(shown, d.delta === "abs" ? 0 : 1)}{unit}
              <span className="muted"> vs 30 d ago</span>
            </div>
          </div>
        );
      })}
    </div>
  );
}
