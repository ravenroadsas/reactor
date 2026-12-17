import { useState } from "react";
import { fmt, fmtVolume } from "../format.js";
import { StatusTag } from "./ui.jsx";

const COLUMNS = [
  { key: "well_id", label: "Well" },
  { key: "status", label: "Status", render: (v) => <StatusTag status={v} /> },
  { key: "field", label: "Field" },
  { key: "type", label: "Type" },
  { key: "first_prod", label: "First prod." },
  { key: "last_oil_rate", label: "Oil (bbl/d)", num: true, f: (v) => fmt(v) },
  { key: "last_gas_rate", label: "Gas (Mcf/d)", num: true, f: (v) => fmt(v) },
  { key: "last_gor", label: "GOR (Mcf/bbl)", num: true, f: (v) => fmt(v, 2) },
  { key: "last_water_cut_pct", label: "Water cut %", num: true, f: (v) => fmt(v, 1) },
  { key: "cum_oil_bbl", label: "Cum oil (bbl)", num: true, f: fmtVolume },
];

// Sorting is pure UI state: it never goes back to R.
export default function WellTable({ wells, selected, onSelect }) {
  const [sort, setSort] = useState({ key: "well_id", dir: 1 });
  const rows = [...wells].sort((a, b) =>
    a[sort.key] > b[sort.key] ? sort.dir : a[sort.key] < b[sort.key] ? -sort.dir : 0
  );
  const toggle = (key) =>
    setSort((s) => ({ key, dir: s.key === key ? -s.dir : COLUMNS.find((c) => c.key === key).num ? -1 : 1 }));

  return (
    <table className="wells">
      <thead>
        <tr>
          {COLUMNS.map((c) => (
            <th key={c.key} className={c.num ? "num" : ""} onClick={() => toggle(c.key)}>
              {c.label}{sort.key === c.key ? (sort.dir > 0 ? " ▲" : " ▼") : ""}
            </th>
          ))}
        </tr>
      </thead>
      <tbody>
        {rows.map((w) => (
          <tr
            key={w.well_id}
            className={w.well_id === selected ? "selected" : ""}
            onClick={() => onSelect(w.well_id)}
          >
            {COLUMNS.map((c) => (
              <td key={c.key} className={c.num ? "num" : ""}>
                {c.render ? c.render(w[c.key]) : c.f ? c.f(w[c.key]) : w[c.key]}
              </td>
            ))}
          </tr>
        ))}
      </tbody>
    </table>
  );
}
