import { useMemo } from "react";
import {
  ResponsiveContainer, ComposedChart, Line, XAxis, YAxis, CartesianGrid, Tooltip, ReferenceLine,
} from "recharts";
import { FL, tooltipStyle } from "./theme.js";
import { fmt } from "../format.js";

const tick = { fill: FL.axis, fontSize: 11 };
const shortDate = (iso) =>
  new Date(iso + "T00:00:00").toLocaleDateString("en-US", { month: "short", year: "2-digit" });

// Two stacked charts sharing the time axis (one unit per axis):
// sector oil rate (bopd) and sector water cut (%). History solid, the
// do-nothing forecast dashed grey, the recommended plan dashed violet.
export default function TrendChart({ trend, asOf, hasPlan }) {
  const rows = useMemo(() => {
    const hist = trend.history.map((r) => ({ date: r.date, oil: r.oil, wc: r.wc }));
    const last = hist[hist.length - 1];
    // repeat the last observed point so the forecast lines start from it
    const joint = { ...last, oil_base: last.oil, wc_base: last.wc, oil_plan: last.oil, wc_plan: last.wc };
    return [...hist.slice(0, -1), joint, ...trend.forecast];
  }, [trend]);

  const panel = (key, unit, color, digits) => (
    <ResponsiveContainer width="100%" height={130}>
      <ComposedChart data={rows} margin={{ top: 8, right: 10, bottom: 0, left: 4 }} syncId="fl-trend">
        <CartesianGrid stroke={FL.grid} vertical={false} />
        <XAxis dataKey="date" tick={tick} tickFormatter={shortDate} minTickGap={50}
               axisLine={{ stroke: FL.grid }} tickLine={false} hide={key === "oil"} />
        <YAxis tick={tick} width={48} axisLine={false} tickLine={false} domain={["auto", "auto"]}
               tickFormatter={(v) => fmt(v)} />
        <Tooltip {...tooltipStyle} labelFormatter={(d) => d}
                 formatter={(v, name) => [`${fmt(v, digits)} ${unit}`, name]} />
        <ReferenceLine x={asOf} stroke="rgba(255,255,255,.35)" strokeDasharray="2 4"
                       label={key === "oil" ? { value: "today", fill: FL.axis, fontSize: 10, position: "insideTopLeft" } : undefined} />
        <Line dataKey={key} name="Observed" stroke={color} dot={false} strokeWidth={1.6} isAnimationActive={false} />
        <Line dataKey={`${key}_base`} name="Do nothing" stroke={FL.baseline} strokeDasharray="5 4" dot={false} strokeWidth={1.6} isAnimationActive={false} />
        {hasPlan && <Line dataKey={`${key}_plan`} name="Recommended plan" stroke={FL.plan} strokeDasharray="5 4" dot={false} strokeWidth={1.8} isAnimationActive={false} />}
      </ComposedChart>
    </ResponsiveContainer>
  );

  return (
    <div className="fl-trend">
      <div className="fl-trend-title">Oil rate · bopd</div>
      {panel("oil", "bopd", FL.oil, 0)}
      <div className="fl-trend-title">Water cut · %</div>
      {panel("wc", "%", FL.water, 1)}
      <div className="fl-legend">
        <span><i className="fl-sw" style={{ background: FL.oil }} /> Oil (observed)</span>
        <span><i className="fl-sw" style={{ background: FL.water }} /> Water cut (observed)</span>
        <span><i className="fl-sw dashed" style={{ borderColor: FL.baseline }} /> Do nothing</span>
        {hasPlan && <span><i className="fl-sw dashed" style={{ borderColor: FL.plan }} /> Recommended plan</span>}
      </div>
    </div>
  );
}
