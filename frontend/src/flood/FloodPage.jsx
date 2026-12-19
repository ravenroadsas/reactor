import { useEffect, useMemo, useState } from "react";
import { useApi, usePoll, postJson } from "../api.js";
import FilterChips from "./FilterChips.jsx";
import SectorMap from "./SectorMap.jsx";
import FloodKpis from "./FloodKpis.jsx";
import TrendChart from "./TrendChart.jsx";
import WellList from "./WellList.jsx";
import AgentPanel from "./AgentPanel.jsx";
import DecisionPanel from "./DecisionPanel.jsx";
import "./flood.css";

// Adaptive waterflood console.
// One GET (/flood/overview) brings everything the page draws; the
// decision queue and activity feed are polled every 10 s; questions and
// decisions are POSTs. All numbers come from R (CRM fit + forecast).
export default function FloodPage() {
  const [historyDays, setHistoryDays] = useState(180);
  const [horizonDays, setHorizonDays] = useState(180);
  const [threshold, setThreshold] = useState(0.8);
  const [wellType, setWellType] = useState("all");
  const [selected, setSelected] = useState(null);
  const [feedKey, setFeedKey] = useState(0);

  const params = { history_days: historyDays, horizon_days: horizonDays, threshold };
  const me = useApi("/whoami");
  const ov = useApi("/flood/overview", { ...params, v: feedKey });
  const feed = usePoll("/flood/feed", 10000, feedKey);
  const data = ov.data;

  const wells = useMemo(() => {
    if (!data) return [];
    const all = [...data.injectors, ...data.producers];
    return wellType === "all" ? all : all.filter((w) => w.type === wellType);
  }, [data, wellType]);

  async function decide(id, decision, reason) {
    await postJson(`/flood/actions/${id}/${decision}`, { reason });
    setFeedKey((k) => k + 1); // refresh feed and well status now
  }

  const user = me.data?.user ?? "…";
  const initials = user.split(/[\s._-]+/).map((s) => s[0]).join("").slice(0, 2).toUpperCase();
  const pending = feed?.actions?.filter((a) => a.status === "pending").length ?? 0;

  return (
    <div className="flood">
      <header className="fl-header">
        <div className="fl-brand">
          <div className="fl-logo" aria-hidden="true"><span /></div>
          <div>
            <div className="fl-title">Adaptive waterflood surveillance <em>//</em> {data?.sector.name ?? "…"}</div>
            <div className="fl-sub">
              React UI · R plumber backend · simulated data · as of {data?.sector.as_of ?? "…"}
            </div>
          </div>
        </div>
        <div className="fl-header-right">
          <a className="fl-link" href="#/">← Production analysis</a>
          <span className={`fl-pill ${ov.error ? "bad" : "ok"}`}>
            <i /> {ov.error ? "R API offline" : `Agent online · ${pending} pending`}
          </span>
          <span className="fl-user" title="From Posit Connect's credentials header">
            <b>{initials}</b> {user}
          </span>
        </div>
      </header>

      <FilterChips
        chips={[
          { label: "Asset", value: "N-7", options: [{ value: "N-7", label: "Sector N-7" }], onChange: () => {} },
          { label: "Horizon", value: horizonDays, onChange: setHorizonDays,
            options: [90, 180, 365].map((d) => ({ value: d, label: `${d} days` })) },
          { label: "History", value: historyDays, onChange: setHistoryDays,
            options: [90, 180, 365, 540].map((d) => ({ value: d, label: d === 540 ? "18 months" : `${d} days` })) },
          { label: "Breakthrough at", value: threshold, onChange: setThreshold,
            options: [0.7, 0.8, 0.9].map((t) => ({ value: t, label: `${Math.round(t * 100)}% WC` })) },
          { label: "Wells", value: wellType, onChange: setWellType,
            options: [{ value: "all", label: "All" }, { value: "producer", label: "Producers" }, { value: "injector", label: "Injectors" }] },
        ]}
        busy={ov.loading}
      />

      {ov.error && <div className="fl-error">⚠ Could not reach the R API: {ov.error}</div>}

      {data && (
        <main className="fl-grid">
          <section className="fl-col">
            <div className="glass">
              <div className="glass-head">
                <h2>Sector map</h2>
                <span className="muted">Schematic pressure contours · psi</span>
              </div>
              <SectorMap data={data} wellType={wellType} selected={selected} onSelect={setSelected} />
            </div>
            <FloodKpis kpis={data.kpis} />
            <div className="glass">
              <div className="glass-head">
                <h2>Production rate &amp; water cut trend</h2>
                <span className="muted">Sector total · forecast dashed</span>
              </div>
              <TrendChart trend={data.trend} asOf={data.sector.as_of} hasPlan={data.recommendation.type !== "none"} />
            </div>
            <div className="glass">
              <div className="glass-head">
                <h2>Wells</h2>
                <span className="muted">{wells.length} shown · 7-day averages</span>
              </div>
              <WellList wells={wells} selected={selected} onSelect={setSelected} />
            </div>
          </section>

          <section className="fl-col">
            <AgentPanel data={data} params={params} />
          </section>

          <section className="fl-col">
            <DecisionPanel feed={feed} onDecide={decide} />
          </section>
        </main>
      )}
    </div>
  );
}
