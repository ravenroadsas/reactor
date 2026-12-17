import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// - `npm run dev`   : React on :5173, /api requests proxied to R on :8000
// - `npm run build` : compiled app written into the R package (inst/www),
//                     where plumber serves it.
export default defineConfig({
  plugins: [react()],
  // Relative asset paths: on Posit Connect the app lives under
  // /content/<guid>/, not at the server root.
  base: "./",
  server: {
    proxy: { "/api": "http://127.0.0.1:8000" },
  },
  build: {
    outDir: "../inst/www",
    emptyOutDir: true,
    chunkSizeWarningLimit: 1000,
  },
});
