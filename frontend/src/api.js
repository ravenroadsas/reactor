// All communication with R goes through this file.
//
// Shiny analogy: in Shiny the browser and R talk over a websocket that
// Shiny manages for you. Here every request is an ordinary HTTP GET that
// returns JSON - you can open any of these URLs in a browser to debug.
import { useEffect, useState } from "react";

// Relative URL: works locally (Vite proxy) and under /content/<guid>/ on Connect.
const BASE = "./api";

export async function getJson(path, params = {}, signal) {
  const qs = new URLSearchParams(params).toString();
  const res = await fetch(`${BASE}${path}${qs ? `?${qs}` : ""}`, { signal });
  if (!res.ok) {
    const body = await res.json().catch(() => ({}));
    throw new Error(body.error || `${res.status} ${res.statusText}`);
  }
  return res.json();
}

// useApi() is the React counterpart of a Shiny reactive(): it re-runs
// whenever one of its inputs (path or params) changes.
export function useApi(path, params = {}) {
  const [state, setState] = useState({ data: null, loading: true, error: null });
  const key = path ? path + JSON.stringify(params) : null;

  useEffect(() => {
    if (!path) {
      setState({ data: null, loading: false, error: null });
      return;
    }
    const ctrl = new AbortController();
    setState((s) => ({ ...s, loading: true, error: null }));
    getJson(path, params, ctrl.signal)
      .then((data) => setState({ data, loading: false, error: null }))
      .catch((err) => {
        if (err.name !== "AbortError") setState({ data: null, loading: false, error: err.message });
      });
    return () => ctrl.abort(); // cancel stale requests when inputs change
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key]);

  return state;
}

// POST JSON to R (plumber passes the body's fields as function arguments).
export async function postJson(path, body = {}) {
  const res = await fetch(`${BASE}${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || `${res.status} ${res.statusText}`);
  return data;
}

// Re-fetch every `ms` milliseconds (and when `refreshKey` changes). This is
// how the page gets "pushed" updates: plumber has no websocket, so the
// browser polls a cheap endpoint. Shiny would push over its websocket.
export function usePoll(path, ms, refreshKey = 0) {
  const [data, setData] = useState(null);
  useEffect(() => {
    let alive = true;
    const load = () => getJson(path).then((d) => alive && setData(d)).catch(() => {});
    load();
    const id = setInterval(load, ms);
    return () => { alive = false; clearInterval(id); };
  }, [path, ms, refreshKey]);
  return data;
}
