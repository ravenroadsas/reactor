import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// shinyreact's "Vite tier": build one IIFE file, www/ui.js (+ www/ui.css),
// which page_react() serves. React is NOT bundled: shinyreact already loads
// React on the page, and its hooks only work with that same copy, so
// "react" is mapped to window.shinyreact.React. (Bundling a second React
// makes the hooks silently return nothing.)
//
// The flood components are imported from ../../frontend/src/flood, the
// same files the plumber version uses. `dedupe` makes their imports of
// recharts and the fonts resolve to this folder's node_modules.
export default defineConfig({
  // Classic JSX (React.createElement) so compiled code needs only the React
  // global, not react/jsx-runtime; every file gets `import React` injected.
  plugins: [react({ jsxRuntime: "classic" })],
  esbuild: { jsxInject: 'import React from "react"' },
  resolve: { dedupe: ["recharts", "@fontsource/ibm-plex-sans", "@fontsource/ibm-plex-sans-condensed", "@fontsource/ibm-plex-mono"] },
  define: { "process.env.NODE_ENV": JSON.stringify("production") },
  build: {
    outDir: "www",
    emptyOutDir: false,
    cssCodeSplit: false,
    lib: { entry: "src/ui.jsx", formats: ["iife"], name: "floodUi", fileName: () => "ui.js" },
    rollupOptions: {
      external: ["react", "react-dom", "react-dom/client"],
      output: {
        assetFileNames: "ui.[ext]",
        globals: {
          react: "window.shinyreact.React",
          "react-dom": "window.shinyreact.ReactDOM",
          "react-dom/client": "window.shinyreact.ReactDOM",
        },
      },
    },
  },
});
