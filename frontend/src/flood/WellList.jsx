import { fmt } from "../format.js";
import { FL } from "./theme.js";

const STATUS = {
  Active: { icon: "●", cls: "ok" },
  Watch: { icon: "▲", cls: "warn" },
  "High water cut": { icon: "◆", cls: "warn" },
  "Pending decision": { icon: "?", cls: "warn" },
  "Adaptive control": { icon: "◎", cls: "info" },
  "Shut-in": { icon: "■", cls: "off" },
};

export default function WellList({ wells, selected, onSelect }) {
  return (
    <div className="fl-wells">
      {wells.map((w) => {
        const st = STATUS[w.status] ?? STATUS.Active;
        const inj = w.type === "injector";
        return (
          <button key={w.well_id} type="button"
                  className={`fl-well-row ${selected === w.well_id ? "sel" : ""}`}
                  onClick={() => onSelect(w.well_id)}>
            <span className="fl-well-icon" style={{ color: inj ? FL.injector : FL.producer }} aria-hidden="true">
              {inj ? "▲" : "●"}
            </span>
            <span className="fl-well-id">{w.well_id}</span>
            <span className="fl-well-metric">
              {inj ? <>{fmt(w.injection_bwpd)} <small>bwpd</small></>
                   : <>{fmt(w.oil_bopd)} <small>bopd</small> · {fmt(w.water_cut_pct, 0)}<small>% WC</small></>}
            </span>
            <span className={`fl-status ${st.cls}`}><span aria-hidden="true">{st.icon}</span> {w.status}</span>
          </button>
        );
      })}
    </div>
  );
}
