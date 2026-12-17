import { fmt, fmtVolume } from "../format.js";

// Plain presentational component: props in, markup out.
// (Shiny analogy: a renderUI() with no reactivity of its own.)
export default function KpiCards({ wells }) {
  const sum = (k) => wells.reduce((acc, w) => acc + (w[k] ?? 0), 0);
  const cards = [
    { label: "Wells", value: fmt(wells.length) },
    { label: "Oil rate", value: fmt(sum("last_oil_rate")), unit: "bbl/d" },
    { label: "Gas rate", value: fmt(sum("last_gas_rate")), unit: "Mcf/d" },
    { label: "Cumulative oil", value: fmtVolume(sum("cum_oil_bbl")), unit: "bbl" },
    { label: "Cumulative gas", value: fmtVolume(sum("cum_gas_mcf")), unit: "Mcf" },
  ];
  return (
    <div className="kpis">
      {cards.map((c) => (
        <div className="card kpi" key={c.label}>
          <div className="kpi-label">{c.label}</div>
          <div className="kpi-value">
            {c.value} {c.unit && <span className="kpi-unit">{c.unit}</span>}
          </div>
        </div>
      ))}
    </div>
  );
}
