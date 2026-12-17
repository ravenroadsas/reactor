export const fmt = (x, digits = 0) =>
  x == null || Number.isNaN(x)
    ? "–"
    : Number(x).toLocaleString("en-US", { maximumFractionDigits: digits, minimumFractionDigits: digits });

// 1234567 -> "1.23 MM", 45200 -> "45.2 M" (oilfield convention: M = thousand)
export const fmtVolume = (x) => {
  if (x == null) return "–";
  if (Math.abs(x) >= 1e6) return `${fmt(x / 1e6, 2)} MM`;
  if (Math.abs(x) >= 1e3) return `${fmt(x / 1e3, 1)} M`;
  return fmt(x);
};

export const monthLabel = (iso) => {
  const d = new Date(iso + "T00:00:00");
  return d.toLocaleDateString("en-US", { month: "short", year: "2-digit" });
};

export const monthYear = (iso) =>
  iso ? new Date(iso + "T00:00:00").toLocaleDateString("en-US", { month: "short", year: "numeric" }).toUpperCase() : "–";

// Fluid colours, checked for colour-blind separation on the dark panel
// surface. Oil = teal, gas = flare orange, water = blue. (The classic
// green/red pair fails deuteranopia checks on a dark background.)
export const COLORS = {
  oil: "#00a888",
  gas: "#e76624",
  water: "#338ced",
  fit: "#c3c9d1",
  grid: "#262b33",
  axis: "#8a939f",
  text: "#d8dde3",
  surface: "#15181d",
};

// Status colours are reserved for well state and always shown with an
// icon + label, never colour alone.
export const STATUS = {
  Producing: { color: "#0aac23", icon: "●" },
  "Low rate": { color: "#fbb315", icon: "▲" },
  "Shut-in": { color: "#dc3c3d", icon: "■" },
};
