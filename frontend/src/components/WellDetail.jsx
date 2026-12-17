import { useApi } from "../api.js";
import { COLORS } from "../format.js";
import TimeChart from "./TimeChart.jsx";
import DeclinePanel from "./DeclinePanel.jsx";
import { Panel } from "./ui.jsx";

export default function WellDetail({ wellId, log }) {
  // Re-fetches automatically whenever wellId changes.
  const { data, loading, error } = useApi(`/wells/${wellId}/production`);

  return (
    <>
      <Panel tag="03" title={`Well ${wellId} · production history`} meta="CALENDAR-DAY RATES">
        {error && <div className="error">⚠ {error}</div>}
        {loading && !data && <div className="muted">Loading production…</div>}
        {data && (
          <div className="grid-2">
            <TimeChart
              title="Liquid rates" unit="bbl/d" data={data} log={log}
              series={[
                { key: "oil_rate", name: "Oil", color: COLORS.oil },
                { key: "water_rate", name: "Water", color: COLORS.water },
              ]}
            />
            <TimeChart
              title="Gas rate" unit="Mcf/d" data={data} log={log}
              series={[{ key: "gas_rate", name: "Gas", color: COLORS.gas }]}
            />
          </div>
        )}
      </Panel>
      <DeclinePanel wellId={wellId} />
    </>
  );
}
