// Small shared building blocks for the control-room look.
import { STATUS } from "../format.js";

export function Panel({ tag, title, meta, children, className = "" }) {
  return (
    <section className={`panel ${className}`}>
      <header className="panel-head">
        <span className="panel-tag">{tag}</span>
        <span className="panel-title">{title}</span>
        {meta && <span className="panel-meta">{meta}</span>}
      </header>
      <div className="panel-body">{children}</div>
    </section>
  );
}

// Segmented switch: a row of buttons where exactly one is active.
// (Shiny analogy: radioButtons(inline = TRUE).)
export function Segmented({ label, options, value, onChange }) {
  return (
    <div className="control">
      {label && <span className="control-label">{label}</span>}
      <div className="segmented" role="radiogroup" aria-label={label}>
        {options.map((o) => {
          const v = typeof o === "string" ? o : o.value;
          const text = typeof o === "string" ? o : o.label;
          return (
            <button
              key={v} type="button" role="radio" aria-checked={v === value}
              className={v === value ? "active" : ""} onClick={() => onChange(v)}
            >
              {text}
            </button>
          );
        })}
      </div>
    </div>
  );
}

export function Lamp({ state = "ok", children, ...rest }) {
  return (
    <span className={`lamp lamp-${state}`} {...rest}>
      <i aria-hidden="true" />
      {children}
    </span>
  );
}

export function StatusTag({ status }) {
  const s = STATUS[status] ?? { color: "#8a939f", icon: "○" };
  return (
    <span className="status-tag">
      <span style={{ color: s.color }} aria-hidden="true">{s.icon}</span> {status}
    </span>
  );
}
