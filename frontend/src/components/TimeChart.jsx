import {
  CartesianGrid, Legend, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis,
} from "recharts";
import { COLORS, fmt, monthLabel } from "../format.js";

const tick = { fill: COLORS.axis, fontSize: 11, fontFamily: "IBM Plex Mono, monospace" };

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
        {title} <span className="chart-unit">[{unit}]</span>
        <span className="chart-scale">{log ? "LOG" : "LIN"}</span>
      </div>
      <ResponsiveContainer width="100%" height={height}>
        <LineChart data={rows} margin={{ top: 8, right: 12, bottom: 0, left: 0 }}>
          <CartesianGrid stroke={COLORS.grid} />
          <XAxis
            dataKey="date" tickFormatter={monthLabel} minTickGap={40}
            tick={tick} stroke={COLORS.grid} tickLine={false}
          />
          <YAxis
            scale={log ? "log" : "auto"} domain={log ? ["auto", "auto"] : [0, "auto"]}
            allowDataOverflow={log} tickFormatter={(v) => fmt(v)} width={60}
            tick={tick} stroke={COLORS.grid} tickLine={false}
          />
          <Tooltip
            labelFormatter={monthLabel}
            formatter={(v, name) => [`${fmt(v, 1)} ${unit}`, name]}
            contentStyle={{
              background: "#0b0d10", border: "1px solid #3a414c", borderRadius: 2,
              fontFamily: "IBM Plex Mono, monospace", fontSize: 12,
            }}
            labelStyle={{ color: COLORS.text, marginBottom: 4 }}
            itemStyle={{ color: COLORS.text }}
            cursor={{ stroke: "#5a636f", strokeDasharray: "3 3" }}
          />
          {series.length > 1 && (
            <Legend
              wrapperStyle={{ fontSize: 12 }}
              formatter={(v) => <span style={{ color: COLORS.text }}>{v}</span>}
            />
          )}
          {series.map((s) => (
            <Line
              key={s.key} dataKey={s.key} name={s.name} stroke={s.color}
              strokeWidth={s.dots ? 0 : 2} strokeDasharray={s.dashed ? "6 4" : undefined}
              dot={s.dots ? { r: 3, fill: s.color, strokeWidth: 0 } : false}
              activeDot={{ r: 5, stroke: COLORS.surface, strokeWidth: 2 }}
              isAnimationActive={false} connectNulls={false}
              legendType={s.dots ? "circle" : "plainline"}
            />
          ))}
        </LineChart>
      </ResponsiveContainer>
    </div>
  );
}
