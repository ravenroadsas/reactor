// Colours for the waterflood console. Oil/water keep the meaning they have
// on the production page; "plan" (the recommended scenario) is violet so it
// is never confused with a fluid; amber is reserved for things that need a
// decision.
export const FL = {
  oil: "#00a888",
  water: "#338ced",
  injector: "#338ced",
  producer: "#00a888",
  plan: "#9887ef",
  baseline: "#c3c9d1",
  action: "#f2a600",
  contour: "#7fb6ff",
  grid: "rgba(255,255,255,.08)",
  axis: "#8f9bb0",
  text: "#e6ecf5",
};

export const tooltipStyle = {
  contentStyle: {
    background: "rgba(12,18,32,.92)", border: "1px solid rgba(255,255,255,.14)",
    borderRadius: 10, fontSize: 12, color: FL.text, backdropFilter: "blur(8px)",
  },
  labelStyle: { color: FL.axis },
};
