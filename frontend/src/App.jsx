import { useEffect, useState } from "react";
import { useApi } from "./api.js";
import { COLORS } from "./format.js";
import KpiCards from "./components/KpiCards.jsx";
import TimeChart from "./components/TimeChart.jsx";
import WellTable from "./components/WellTable.jsx";
import WellDetail from "./components/WellDetail.jsx";

// App-level state = the "inputs" of the dashboard.
// Child components receive values as props and report changes through
// callbacks (onSelect, onChange) - data flows down, events flow up.
export default function App() {
  const [field, setField] = useState("");
  const [selectedWell, setSelectedWell] = useState(null);
  const [log, setLog] = useState(true);

  const me = useApi("/whoami");
  const fields = useApi("/fields");
  const wells = useApi("/wells", { field });
  const fieldProd = useApi("/production", { field });

  // Keep the selected well valid when the field filter changes.
  useEffect(() => {
    if (!wells.data?.length) return;
    if (!wells.data.some((w) => w.well_id === selectedWell)) {
      setSelectedWell(wells.data[0].well_id);
    }
  }, [wells.data]); // eslint-disable-line react-hooks/exhaustive-deps

  return (
    <div className="app">
      <header>
        <div>
          <h1>Well Production Analysis</h1>
          <div className="muted">React frontend · R (plumber) backend · demo data</div>
        </div>
        <div className="header-controls">
          <label>
            Field
            <select value={field} onChange={(e) => setField(e.target.value)}>
              <option value="">All fields</option>
              {fields.data?.map((f) => (
                <option key={f.field} value={f.field}>{f.field}</option>
              ))}
            </select>
          </label>
          <label className="check">
            <input type="checkbox" checked={log} onChange={(e) => setLog(e.target.checked)} />
            Log scale
          </label>
          <span className="user" title="From Posit Connect's credentials header">
            {me.data?.user ?? "…"}
          </span>
        </div>
      </header>

      {wells.error && <div className="error">Could not reach the R API: {wells.error}</div>}
      {wells.data && <KpiCards wells={wells.data} />}

      <section className="card">
        <h2>{field || "All fields"}: monthly production</h2>
        {fieldProd.data && (
          <div className="grid-2">
            <TimeChart
              title="Liquids" unit="bbl/month" data={fieldProd.data} log={log}
              series={[
                { key: "oil_bbl", name: "Oil", color: COLORS.oil },
                { key: "water_bbl", name: "Water", color: COLORS.water },
              ]}
            />
            <TimeChart
              title="Gas" unit="Mcf/month" data={fieldProd.data} log={log}
              series={[{ key: "gas_mcf", name: "Gas", color: COLORS.gas }]}
            />
          </div>
        )}
      </section>

      <section className="card">
        <h2>Wells <span className="muted">(latest month · click a row)</span></h2>
        {wells.data && (
          <WellTable wells={wells.data} selected={selectedWell} onSelect={setSelectedWell} />
        )}
      </section>

      {selectedWell && <WellDetail wellId={selectedWell} log={log} />}

      <footer className="muted">
        API docs: <a href="./__docs__/">__docs__/</a> · try{" "}
        <a href="./api/wells">./api/wells</a>
      </footer>
    </div>
  );
}
