import {
  CartesianGrid, Legend, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis,
} from "recharts";
import { COLORS, fmt, monthLabel } from "../format.js";

/**
 * Reusable time-series chart (one y-axis, one unit).
 *
 * series: [{ key, name, color, dashed?, dots? }]
 * Values <= 0 are dropped on a log scale (shut-in months).
 */
export default function TimeChart({ title, unit, data, series, log = false, height = 240 }) {
  const rows = log
    ? data.map((d) => {
        const r = { ...d };
        series.forEach((s) => { if (!(r[s.key] > 0)) r[s.key] = null; });
        return r;
      })
    : data;

  return (
    <div className="chart">
      <div className="chart-title">
        {title} <span className="muted">({unit})</span>
      </div>
      <ResponsiveContainer width="100%" height={height}>
        <LineChart data={rows} margin={{ top: 8, right: 16, bottom: 0, left: 8 }}>
          <CartesianGrid stroke={COLORS.grid} vertical={false} />
          <XAxis
            dataKey="date" tickFormatter={monthLabel} minTickGap={40}
            tick={{ fill: COLORS.axis, fontSize: 12 }} stroke={COLORS.grid}
          />
          <YAxis
            scale={log ? "log" : "auto"} domain={log ? ["auto", "auto"] : [0, "auto"]}
            allowDataOverflow={log} tickFormatter={(v) => fmt(v)} width={64}
            tick={{ fill: COLORS.axis, fontSize: 12 }} stroke={COLORS.grid}
          />
          <Tooltip
            labelFormatter={monthLabel}
            formatter={(v, name) => [`${fmt(v, 1)} ${unit}`, name]}
          />
          {series.length > 1 && (
            <Legend
              iconType="plainline" wrapperStyle={{ fontSize: 13 }}
              formatter={(v) => <span style={{ color: "#191919" }}>{v}</span>}
            />
          )}
          {series.map((s) => (
            <Line
              key={s.key} dataKey={s.key} name={s.name} stroke={s.color}
              strokeWidth={2} strokeDasharray={s.dashed ? "6 4" : undefined}
              dot={s.dots ? { r: 3, fill: s.color, strokeWidth: 0 } : false}
              activeDot={{ r: 5 }} isAnimationActive={false} connectNulls={false}
              legendType={s.dots ? "circle" : "plainline"}
            />
          ))}
        </LineChart>
      </ResponsiveContainer>
    </div>
  );
}
