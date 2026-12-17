import { useState } from "react";
import { useApi } from "../api.js";
import { COLORS, fmt, fmtVolume } from "../format.js";
import TimeChart from "./TimeChart.jsx";

const MODELS = ["hyperbolic", "exponential", "harmonic"];

// The controls are React state; every change triggers one call to R,
// which fits the Arps curve and returns the forecast.
// (Shiny analogy: inputs -> reactive() -> renderPlot(), but the "reactive"
// runs in R behind an HTTP endpoint.)
export default function DeclinePanel({ wellId }) {
  const [model, setModel] = useState("hyperbolic");
  const [years, setYears] = useState(10);
  const [econLimit, setEconLimit] = useState(5);

  const { data, loading, error } = useApi(`/wells/${wellId}/decline`, {
    model,
    forecast_months: years * 12,
    econ_limit: econLimit,
  });

  return (
    <div className="decline">
      <h3>Decline curve analysis (oil)</h3>
      <div className="controls">
        <label>
          Model
          <select value={model} onChange={(e) => setModel(e.target.value)}>
            {MODELS.map((m) => <option key={m} value={m}>{m}</option>)}
          </select>
        </label>
        <label>
          Forecast horizon: <strong>{years} yr</strong>
          <input type="range" min={1} max={30} value={years} onChange={(e) => setYears(+e.target.value)} />
        </label>
        <label>
          Economic limit (bbl/d)
          <input type="number" min={0} step={1} value={econLimit}
            onChange={(e) => setEconLimit(Math.max(0, +e.target.value))} />
        </label>
        {loading && <span className="muted">fitting in R…</span>}
      </div>

      {error && <div className="error">{error}</div>}
      {data && (
        <div className="grid-decline">
          <TimeChart
            title="Oil rate: history, fit and forecast" unit="bbl/d" log height={300}
            data={mergeSeries(data)}
            series={[
              { key: "oil_rate", name: "Actual", color: COLORS.oil, dots: true },
              { key: "fitted_rate", name: `Arps fit (${data.params.model})`, color: COLORS.fit },
              { key: "rate", name: "Forecast", color: COLORS.oil, dashed: true },
            ]}
          />
          <dl className="params">
            <Param label="qi" value={`${fmt(data.params.qi)} bbl/d`} />
            <Param label="Di (1st-year effective)" value={`${fmt(data.params.di_annual_pct, 1)} %/yr`} />
            <Param label="b-factor" value={fmt(data.params.b, 2)} />
            <Param label="R² (log rate)" value={fmt(data.params.r_squared, 3)} />
            <hr />
            <Param label="Cumulative oil" value={`${fmtVolume(data.cum_oil_bbl)} bbl`} />
            <Param label="Remaining reserves" value={`${fmtVolume(data.remaining_bbl)} bbl`} />
            <Param label="EUR" value={`${fmtVolume(data.eur_bbl)} bbl`} strong />
            <Param label="Forecast ends" value={data.forecast_end ?? "below limit now"} />
          </dl>
        </div>
      )}
    </div>
  );
}

function Param({ label, value, strong }) {
  return (
    <div className={strong ? "param strong" : "param"}>
      <dt>{label}</dt>
      <dd>{value}</dd>
    </div>
  );
}

// History and forecast come back as two arrays; the chart wants one,
// keyed by date. The last history point also starts the forecast line
// so the two connect.
function mergeSeries({ history, forecast }) {
  const rows = history.map((h) => ({ date: h.date, oil_rate: h.oil_rate, fitted_rate: h.fitted_rate }));
  if (rows.length && forecast.length) {
    const last = rows[rows.length - 1];
    last.rate = last.fitted_rate;
  }
  return rows.concat(forecast.map((f) => ({ date: f.date, rate: f.rate })));
}
