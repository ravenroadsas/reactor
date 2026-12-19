// Entry point. page_react() loads React and the shinyreact hooks onto the
// page first (window.shinyreact), then this file (www/ui.js after build).
import "@fontsource/ibm-plex-sans/latin-400.css";
import "@fontsource/ibm-plex-sans/latin-600.css";
import "@fontsource/ibm-plex-sans-condensed/latin-500.css";
import "@fontsource/ibm-plex-sans-condensed/latin-600.css";
import "@fontsource/ibm-plex-mono/latin-400.css";
import "@fontsource/ibm-plex-mono/latin-500.css";
import "../../../frontend/src/styles.css";
import "./extra.css";
import FloodApp from "./FloodApp.jsx";

const { ReactDOM } = window.shinyreact;
ReactDOM.createRoot(document.body.appendChild(document.createElement("div"))).render(<FloodApp />);
