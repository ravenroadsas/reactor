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

// Fluid colours follow the industry convention (oil green, gas red, water blue).
export const COLORS = {
  oil: "#008a17",
  gas: "#ec4647",
  water: "#257de0",
  fit: "#4d4d4d",
  grid: "#e6e6e6",
  axis: "#666666",
};
