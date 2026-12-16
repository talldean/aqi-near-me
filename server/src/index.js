// AQI Near Me server (Cloudflare Worker).
//
// Every 15 minutes (just after AirNow's usual :25 and :55 updates, and in between
// in case an update is late), the scheduled job downloads
// AirNow's public reportingarea.dat file and keeps each US reporting area's
// current reading in KV. A watch asks for its grid cell (GET /v1/cell?y=&x=)
// and gets the few areas it might be nearest to; it picks the nearest itself,
// so its location never leaves the watch. No API key is needed anywhere.
//
// Data: U.S. EPA AirNow and the agencies that report to it. Preliminary data;
// values are passed on as received. See ../airnow-data-use-guidelines.md.

import { FILE_URL, parse, cell, actionDays } from "./airnow.js";
import { estimate } from "./om.js";

const UA = "aqi-near-me/1 (Garmin Connect IQ app; https://github.com/talldean/aqi-near-me)";
const WAIT_MAX = 5; // seconds, for /v1/wait
let mem = null; // { at, data }: this instance's copy of KV, kept a few minutes

async function areas(env) {
  if (mem && Date.now() - mem.at < 5 * 60 * 1000) return mem.data;
  const data = await env.AQ.get("areas", "json");
  if (data) mem = { at: Date.now(), data };
  return data;
}

function json(body, status, maxAge) {
  return new Response(JSON.stringify(body), { status, headers: {
    "content-type": "application/json",
    "cache-control": maxAge ? `public, max-age=${maxAge}` : "no-store" } });
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (url.pathname === "/") {
      return new Response("AQI Near Me server. Air quality data: U.S. EPA AirNow (https://www.airnow.gov) " +
        "and the agencies that report to it. AirNow data are preliminary.\n" +
        "Estimates: Open-Meteo.com (CC BY 4.0), model data from the Copernicus Atmosphere Monitoring Service (CAMS).\n",
        { headers: { "content-type": "text/plain" } });
    }
    if (url.pathname === "/v1/wait" && req.method === "GET") {
      // The watch app's background service waits a few seconds after an AQI
      // Alert before it exits (a notification sent right before exit can be
      // lost; it can't sleep or use a timer). This answers after `s` seconds,
      // at most WAIT_MAX, so one request covers the wait. Waiting uses no CPU.
      const s = Math.min(WAIT_MAX, Math.max(0, Number(url.searchParams.get("s")) || 0));
      await new Promise(r => setTimeout(r, s * 1000));
      return new Response("ok\n", { headers: { "content-type": "text/plain", "cache-control": "no-store" } });
    }
    const om = url.pathname === "/v1/om";
    if ((url.pathname !== "/v1/cell" && !om) || req.method !== "GET") return json({ e: "notfound" }, 404);
    const y = Number(url.searchParams.get("y")), x = Number(url.searchParams.get("x"));
    if (!Number.isInteger(y) || !Number.isInteger(x) || Math.abs(y) > 450 || Math.abs(x) > 720) {
      return json({ e: "badcell" }, 400);
    }
    if (om) {
      // Open-Meteo estimate for the cell, through this server (see om.js)
      const r = await estimate(env.DB, y, x, Math.floor(Date.now() / 1000));
      return r.e ? json(r, r.e === "noest" ? 200 : 503) : json(r, 200, 300);
    }
    const data = await areas(env);
    if (!data) return json({ e: "nodata" }, 503);
    return json({ t: data.t, a: cell(data.a, y, x) }, 200, 300);
  },

  async scheduled(event, env, ctx) {
    const res = await fetch(FILE_URL, { headers: { "user-agent": UA } });
    if (!res.ok) throw new Error("AirNow file: HTTP " + res.status);
    const t = Math.floor(Date.parse(res.headers.get("last-modified") || "") / 1000) || Math.floor(Date.now() / 1000);
    // Unchanged file: skip the parse and the KV write (free plan: 1,000 writes a day).
    const old = await areas(env);
    if (old && old.t === t) { await res.body?.cancel(); return; }
    const text = await res.text();
    const a = parse(text);
    // A short or broken file must not replace good data.
    if (a.length < 100) throw new Error("AirNow file: only " + a.length + " areas");
    await env.AQ.put("areas", JSON.stringify({ t, a }));
    mem = null;
    try {
      await logActionDays(env, text, t);
    } catch (e) {
      console.log("Action Day log: " + e); // never costs the readings
    }
  },
};

// Action Day log, to learn how far ahead AirNow's Action Days appear: KV
// "actiondays" is {"area|state|yyyymmdd": [first seen (file time, epoch s),
// issued yyyymmdd, pollutant], ...}. Written only when a new one appears;
// entries for days more than LOG_DAYS ago are dropped then, and past
// LOG_MAX entries the ones first seen longest ago go too (a hard cap on its size).
// Read it with: npx wrangler kv key get --binding AQ --remote actiondays
const LOG_DAYS = 45;
const LOG_MAX = 2000;   // about 110 KB

async function logActionDays(env, text, t) {
  const seen = actionDays(text);
  if (!seen.length) return;
  const log = (await env.AQ.get("actiondays", "json")) || {};
  let added = false;
  for (const [k, issued, p] of seen) {
    if (!log[k]) { log[k] = [t, issued, p]; added = true; }
  }
  if (!added) return;
  const cut = new Date((t - LOG_DAYS * 86400) * 1000);
  const oldest = cut.getUTCFullYear() * 10000 + (cut.getUTCMonth() + 1) * 100 + cut.getUTCDate();
  for (const k of Object.keys(log)) {
    if (Number(k.slice(k.lastIndexOf("|") + 1)) < oldest) delete log[k];
  }
  const keys = Object.keys(log);
  if (keys.length > LOG_MAX) {
    keys.sort((a, b) => log[a][0] - log[b][0]);
    for (const k of keys.slice(0, keys.length - LOG_MAX)) delete log[k];
  }
  await env.AQ.put("actiondays", JSON.stringify(log));
}

