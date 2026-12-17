import { memo, useEffect, useMemo, useState } from "react";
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

// Only one page of rows is in the DOM at a time. Search, sort and paging
// run in the browser on the full list (1000 wells sort in < 1 ms; it is
// drawing thousands of table cells that is slow), so none of them call R.
const PAGE_SIZE = 50;

export default function WellTable({ wells, selected, onSelect }) {
  const [sort, setSort] = useState({ key: "well_id", dir: 1 });
  const [query, setQuery] = useState("");
  const [page, setPage] = useState(0);

  const rows = useMemo(() => {
    const q = query.trim().toLowerCase();
    const filtered = q
      ? wells.filter((w) => `${w.well_id} ${w.well_name} ${w.status} ${w.type}`.toLowerCase().includes(q))
      : wells;
    return [...filtered].sort((a, b) =>
      a[sort.key] > b[sort.key] ? sort.dir : a[sort.key] < b[sort.key] ? -sort.dir : 0
    );
  }, [wells, query, sort]);

  // Back to the first page whenever the list itself changes.
  useEffect(() => setPage(0), [wells, query, sort]);

  const pages = Math.max(1, Math.ceil(rows.length / PAGE_SIZE));
  const visible = rows.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);
  const toggle = (key) =>
    setSort((s) => ({ key, dir: s.key === key ? -s.dir : COLUMNS.find((c) => c.key === key).num ? -1 : 1 }));

  return (
    <>
      <div className="table-tools">
        <input
          type="search" className="search" placeholder="Search well, status, type…"
          value={query} onChange={(e) => setQuery(e.target.value)} aria-label="Search wells"
        />
        <span className="table-count">
          {rows.length === wells.length ? `${fmt(wells.length)} WELLS` : `${fmt(rows.length)} OF ${fmt(wells.length)} WELLS`}
        </span>
      </div>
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
          {visible.map((w) => (
            <Row key={w.well_id} well={w} isSelected={w.well_id === selected} onSelect={onSelect} />
          ))}
        </tbody>
      </table>
      {pages > 1 && (
        <div className="pager">
          <button type="button" onClick={() => setPage(0)} disabled={page === 0}>«</button>
          <button type="button" onClick={() => setPage(page - 1)} disabled={page === 0}>‹ Prev</button>
          <span>PAGE {page + 1} / {pages}</span>
          <button type="button" onClick={() => setPage(page + 1)} disabled={page >= pages - 1}>Next ›</button>
          <button type="button" onClick={() => setPage(pages - 1)} disabled={page >= pages - 1}>»</button>
        </div>
      )}
    </>
  );
}

// memo(): selecting a well re-renders only the two rows whose
// `isSelected` changed, not the whole page.
const Row = memo(function Row({ well, isSelected, onSelect }) {
  return (
    <tr className={isSelected ? "selected" : ""} onClick={() => onSelect(well.well_id)}>
      {COLUMNS.map((c) => (
        <td key={c.key} className={c.num ? "num" : ""}>
          {c.render ? c.render(well[c.key]) : c.f ? c.f(well[c.key]) : well[c.key]}
        </td>
      ))}
    </tr>
  );
});
