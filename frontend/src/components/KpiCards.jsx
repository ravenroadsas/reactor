import { fmt, fmtVolume } from "../format.js";

// Plain presentational component: props in, markup out.
// (Shiny analogy: a renderUI() with no reactivity of its own.)
export default function KpiCards({ wells }) {
  const sum = (k) => wells.reduce((acc, w) => acc + (w[k] ?? 0), 0);
  const producing = wells.filter((w) => w.status !== "Shut-in").length;
  const cards = [
    { label: "Wells on line", value: `${producing}/${wells.length}` },
    { label: "Oil rate", value: fmt(sum("last_oil_rate")), unit: "BBL/D", color: "var(--oil)" },
    { label: "Gas rate", value: fmt(sum("last_gas_rate")), unit: "MCF/D", color: "var(--gas)" },
    { label: "Water rate", value: fmt(sum("last_water_rate")), unit: "BBL/D", color: "var(--water)" },
    { label: "Cum. oil", value: fmtVolume(sum("cum_oil_bbl")), unit: "BBL" },
    { label: "Cum. gas", value: fmtVolume(sum("cum_gas_mcf")), unit: "MCF" },
  ];
  return (
    <div className="kpis">
      {cards.map((c) => (
        <div className="kpi" key={c.label} style={c.color ? { "--kpi-accent": c.color } : undefined}>
          <div className="kpi-label">{c.label}</div>
          <div className="kpi-value">
            {c.value}
            {c.unit && <span className="kpi-unit">{c.unit}</span>}
          </div>
        </div>
      ))}
    </div>
  );
}
