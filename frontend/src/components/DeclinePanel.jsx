import { useState } from "react";
import { useApi } from "../api.js";
import { COLORS, fmt, fmtVolume } from "../format.js";
import TimeChart from "./TimeChart.jsx";
import { Panel, Segmented } from "./ui.jsx";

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
    <Panel tag="04" title={`Well ${wellId} · decline curve analysis (oil)`} meta={loading ? "FITTING IN R…" : "ARPS"}>
      <div className="controls">
        <Segmented label="Model" options={MODELS} value={model} onChange={setModel} />
        <div className="control">
          <span className="control-label">Forecast horizon</span>
          <div className="slider">
            <input type="range" min={1} max={30} value={years} onChange={(e) => setYears(+e.target.value)} />
            <span className="readout">{String(years).padStart(2, "0")} YR</span>
          </div>
        </div>
        <div className="control">
          <span className="control-label">Economic limit</span>
          <div className="number-input">
            <input type="number" min={0} step={1} value={econLimit}
              onChange={(e) => setEconLimit(Math.max(0, +e.target.value))} />
            <span>BBL/D</span>
          </div>
        </div>
      </div>

      {error && <div className="error">⚠ {error}</div>}
      {data && (
        <div className="grid-decline">
          <TimeChart
            title="Oil rate: actual, fit, forecast" unit="bbl/d" log height={320}
            data={mergeSeries(data)}
            series={[
              { key: "oil_rate", name: "Actual", color: COLORS.oil, dots: true },
              { key: "fitted_rate", name: `Arps fit (${data.params.model})`, color: COLORS.fit },
              { key: "rate", name: "Forecast", color: COLORS.oil, dashed: true },
            ]}
          />
          <div className="readouts">
            <div className="readout-group">Fit parameters</div>
            <Param label="qi" value={fmt(data.params.qi)} unit="BBL/D" />
            <Param label="Di 1st-yr eff." value={fmt(data.params.di_annual_pct, 1)} unit="%/YR" />
            <Param label="b-factor" value={fmt(data.params.b, 2)} />
            <Param label="R² log-rate" value={fmt(data.params.r_squared, 3)} />
            <div className="readout-group">Reserves</div>
            <Param label="Cumulative" value={fmtVolume(data.cum_oil_bbl)} unit="BBL" />
            <Param label="Remaining" value={fmtVolume(data.remaining_bbl)} unit="BBL" />
            <Param label="EUR" value={fmtVolume(data.eur_bbl)} unit="BBL" strong />
            <Param label="Forecast end" value={data.forecast_end ?? "BELOW LIMIT"} />
          </div>
        </div>
      )}
    </Panel>
  );
}

function Param({ label, value, unit, strong }) {
  return (
    <div className={strong ? "param strong" : "param"}>
      <span className="param-label">{label}</span>
      <span className="param-value">
        {value}
        {unit && <span className="param-unit">{unit}</span>}
      </span>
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
