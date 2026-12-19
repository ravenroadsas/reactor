import { useEffect, useRef, useState } from "react";

// A row of "chip" dropdowns: label + current value; click opens a menu.
export default function FilterChips({ chips, busy }) {
  return (
    <div className="fl-chips" role="toolbar" aria-label="Filters">
      {chips.map((c) => <Chip key={c.label} {...c} />)}
      {busy && <span className="fl-busy">Updating…</span>}
    </div>
  );
}

function Chip({ label, value, options, onChange }) {
  const [open, setOpen] = useState(false);
  const ref = useRef(null);
  const current = options.find((o) => o.value === value)?.label ?? String(value);
  const single = options.length < 2;

  // close when clicking anywhere else
  useEffect(() => {
    if (!open) return;
    const close = (e) => { if (!ref.current?.contains(e.target)) setOpen(false); };
    document.addEventListener("mousedown", close);
    return () => document.removeEventListener("mousedown", close);
  }, [open]);

  return (
    <div className="fl-chip-wrap" ref={ref}>
      <button
        type="button"
        className={`fl-chip ${open ? "open" : ""}`}
        aria-haspopup="listbox"
        aria-expanded={open}
        disabled={single}
        onClick={() => setOpen((o) => !o)}
      >
        <span className="fl-chip-label">{label}</span>
        <span className="fl-chip-value">{current}</span>
        {!single && <span className="fl-chip-caret" aria-hidden="true">▾</span>}
      </button>
      {open && (
        <ul className="fl-menu" role="listbox" aria-label={label}>
          {options.map((o) => (
            <li key={o.value}>
              <button
                type="button"
                role="option"
                aria-selected={o.value === value}
                className={o.value === value ? "sel" : ""}
                onClick={() => { onChange(o.value); setOpen(false); }}
              >
                {o.label}
              </button>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
