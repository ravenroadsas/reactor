import { useEffect, useState } from "react";
import { useApi } from "./api.js";
import { COLORS, monthYear } from "./format.js";
import KpiCards from "./components/KpiCards.jsx";
import TimeChart from "./components/TimeChart.jsx";
import WellTable from "./components/WellTable.jsx";
import WellDetail from "./components/WellDetail.jsx";
import { Lamp, Panel, Segmented } from "./components/ui.jsx";

// App-level state = the "inputs" of the dashboard.
// Child components receive values as props and report changes through
// callbacks (onSelect, onChange) - data flows down, events flow up.
export default function App() {
  const [field, setField] = useState("");
  const [selectedWell, setSelectedWell] = useState(null);
  const [scale, setScale] = useState("log");
  const log = scale === "log";

  const health = useApi("/health");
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

  const asOf = fieldProd.data?.at(-1)?.date;
  const apiState = health.error ? "alarm" : health.data ? "ok" : "idle";

  return (
    <div className="app">
      <header className="topbar">
        <div className="brand">
          <div className="brand-mark">WP</div>
          <div>
            <div className="brand-title">Production Surveillance</div>
            <div className="brand-sub">wellprod · React UI / R plumber backend · simulated data</div>
          </div>
        </div>
        <div className="lamps">
          <a className="page-link" href="#/flood">Waterflood console →</a>
          <Lamp state={apiState}>R API {health.error ? "OFFLINE" : health.data ? "ONLINE" : "…"}</Lamp>
          <Lamp state="info">DATA AS OF {monthYear(asOf)}</Lamp>
          <Lamp state="info" title="From Posit Connect's credentials header">
            OPERATOR {me.data?.user?.toUpperCase() ?? "…"}
          </Lamp>
        </div>
      </header>
      <div className="hazard" aria-hidden="true" />

      <div className="toolbar">
        <Segmented
          label="Field"
          value={field}
          onChange={setField}
          options={[{ value: "", label: "All fields" }, ...(fields.data ?? []).map((f) => f.field)]}
        />
        <Segmented
          label="Rate axis"
          value={scale}
          onChange={setScale}
          options={[{ value: "log", label: "Log" }, { value: "lin", label: "Linear" }]}
        />
      </div>

      {wells.error && <div className="error">⚠ Could not reach the R API: {wells.error}</div>}
      {wells.data && <KpiCards wells={wells.data} />}

      <Panel tag="01" title={`${field || "All fields"} · monthly production`} meta="SUM OF WELLS">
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
      </Panel>

      <Panel tag="02" title="Well register" meta="LATEST MONTH · CLICK A ROW TO INSPECT">
        {wells.data && (
          <WellTable wells={wells.data} selected={selectedWell} onSelect={setSelectedWell} />
        )}
      </Panel>

      {selectedWell && <WellDetail wellId={selectedWell} log={log} />}

      <footer>
        API: <a href="./__docs__/">./__docs__/</a> · <a href="./api/wells">./api/wells</a>
        {health.data && <span> · {health.data.r_version}</span>}
      </footer>
    </div>
  );
}
