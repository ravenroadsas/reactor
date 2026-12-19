import { useMemo, useState } from "react";
import { FL } from "./theme.js";
import { fmt } from "../format.js";

// Hand-drawn SVG map: contour polylines from R (grDevices::contourLines),
// connectivity links, wells. Coordinates are metres, y pointing north.
export default function SectorMap({ data, wellType, selected, onSelect }) {
  const { map, connectivity: cx, recommendation: rec } = data;
  const S = map.size;
  const pad = 80;
  const [hover, setHover] = useState(null);
  const yy = (y) => S - y; // SVG y grows downward

  const byId = useMemo(() => {
    const m = {};
    [...data.injectors, ...data.producers].forEach((w) => { m[w.well_id] = w; });
    return m;
  }, [data]);

  // Links for connectivities above 0.12, width by strength
  const links = [];
  cx.injectors.forEach((i, r) => cx.producers.forEach((p, c) => {
    const f = cx.matrix[r][c];
    if (f >= 0.12) links.push({ i, p, f, key: `${i}-${p}`, rec: rec.injector === i && rec.producer === p });
  }));

  const showInj = wellType !== "producer";
  const showProd = wellType !== "injector";
  const lo = map.levels[0], hi = map.levels[map.levels.length - 1];
  const tip = hover && byId[hover];

  return (
    <div className="fl-map">
      <svg viewBox={`${-pad} ${-pad} ${S + 2 * pad} ${S + 2 * pad}`} role="img"
           aria-label="Sector map with pressure contours, injectors and producers">
        <defs>
          <radialGradient id="flGlowInj">
            <stop offset="0%" stopColor={FL.injector} stopOpacity=".55" />
            <stop offset="100%" stopColor={FL.injector} stopOpacity="0" />
          </radialGradient>
          <radialGradient id="flGlowProd">
            <stop offset="0%" stopColor={FL.producer} stopOpacity=".45" />
            <stop offset="100%" stopColor={FL.producer} stopOpacity="0" />
          </radialGradient>
        </defs>
        <rect x="0" y="0" width={S} height={S} rx="24" className="fl-map-bg" />

        {map.contours.map((c, k) => {
          const t = (c.level - lo) / (hi - lo || 1);
          return (
            <polyline key={k} fill="none" stroke={FL.contour} strokeOpacity={0.18 + 0.5 * t}
                      strokeWidth={c.level % 400 === 0 ? 5 : 2.5}
                      points={c.points.map(([x, y]) => `${x},${yy(y)}`).join(" ")} />
          );
        })}
        {map.contours.filter((c) => c.level % 400 === 0 && c.points.length > 12).map((c, k) => {
          const [x, y] = c.points[Math.floor(c.points.length / 3)];
          return <text key={`l${k}`} x={x} y={yy(y)} className="fl-contour-label">{c.level}</text>;
        })}

        {showInj && showProd && links.map((l) => {
          const a = byId[l.i], b = byId[l.p];
          return (
            <line key={l.key} x1={a.x} y1={yy(a.y)} x2={b.x} y2={yy(b.y)}
                  stroke={l.rec ? FL.action : FL.injector} strokeOpacity={l.rec ? 0.95 : 0.35}
                  strokeWidth={6 + l.f * 40} strokeDasharray={l.rec ? "28 18" : undefined}
                  strokeLinecap="round" className={l.rec ? "fl-flow" : ""} />
          );
        })}

        {showInj && data.injectors.map((w) => (
          <g key={w.well_id} transform={`translate(${w.x},${yy(w.y)})`} className="fl-well"
             onMouseEnter={() => setHover(w.well_id)} onMouseLeave={() => setHover(null)}
             onClick={() => onSelect(w.well_id)}>
            <circle r="150" fill="url(#flGlowInj)" />
            {w.status !== "Active" && <circle r="78" fill="none" stroke={FL.action} strokeWidth="8" />}
            <path d="M0,-52 L46,30 L-46,30 Z" fill={FL.injector}
                  stroke={selected === w.well_id ? "#fff" : "rgba(255,255,255,.5)"} strokeWidth={selected === w.well_id ? 10 : 4} />
            <text y="100" className="fl-well-label">{w.well_id}</text>
          </g>
        ))}
        {showProd && data.producers.map((w) => (
          <g key={w.well_id} transform={`translate(${w.x},${yy(w.y)})`} className="fl-well"
             onMouseEnter={() => setHover(w.well_id)} onMouseLeave={() => setHover(null)}
             onClick={() => onSelect(w.well_id)}>
            <circle r="140" fill="url(#flGlowProd)" />
            {w.status !== "Active" && <circle r="70" fill="none" stroke={FL.action} strokeWidth="8" />}
            <circle r="40" fill={FL.producer}
                    stroke={selected === w.well_id ? "#fff" : "rgba(255,255,255,.5)"} strokeWidth={selected === w.well_id ? 10 : 4} />
            <text y="100" className="fl-well-label">{w.well_id}</text>
          </g>
        ))}
      </svg>

      {tip && (
        <div className="fl-map-tip">
          <b>{tip.well_id}</b> · {tip.type}
          {tip.type === "producer"
            ? <> · {fmt(tip.oil_bopd)} bopd · WC {fmt(tip.water_cut_pct, 1)}%</>
            : <> · {fmt(tip.injection_bwpd)} bwpd</>}
          <div className="muted">{tip.status}</div>
        </div>
      )}

      <div className="fl-legend">
        <span><svg width="12" height="12" viewBox="-6 -6 12 12"><path d="M0,-5 L5,4 L-5,4 Z" fill={FL.injector} /></svg> Injector</span>
        <span><svg width="12" height="12" viewBox="-6 -6 12 12"><circle r="4.5" fill={FL.producer} /></svg> Producer</span>
        <span><i className="fl-sw" style={{ background: FL.injector, opacity: 0.5 }} /> Connectivity &gt; 0.12</span>
        <span><i className="fl-sw dashed" style={{ borderColor: FL.action }} /> Recommended change</span>
        <span><svg width="14" height="14" viewBox="-7 -7 14 14"><circle r="5.5" fill="none" stroke={FL.action} strokeWidth="1.5" /></svg> Watch / pending</span>
      </div>
    </div>
  );
}
