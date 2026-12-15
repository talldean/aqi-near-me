// Open-Meteo estimate by grid cell, for watches set to "never send my
// location to a third party" (GET /v1/om?y=&x=).
//
// The watch sends only its grid cell, as for /v1/cell. On a cache miss this
// server asks Open-Meteo for the cell's center, so Open-Meteo sees neither the
// user's location nor their IP address. The answer is a few days of hourly
// forecast; each request reads the current hour from it, and a cell is asked
// for again only after REFRESH (the CAMS models run once or twice a day).
//
// Data: Open-Meteo.com (CC BY 4.0), model data from the Copernicus Atmosphere
// Monitoring Service (CAMS). Values are passed on as received.
// See ../open-meteo-data-use-guidelines.md.

import { CELL_LAT, CELL_LON } from "./airnow.js";

export const OM_URL = "https://air-quality-api.open-meteo.com/v1/air-quality";
export const REFRESH = 6 * 3600;        // ask Open-Meteo again after 6 hours
export const DAILY_CAP = 8000;          // Open-Meteo fetches a day (free limit 10,000)

const UA = "aqi-near-me/1 (Garmin Connect IQ app; https://github.com/talldean/aqi-near-me)";
const mem = new Map();                  // this instance's copy of rows, by cell
let ready = false;                      // table created in this instance

export function center(y, x) {
  return [Number(((y + 0.5) * CELL_LAT).toFixed(4)), Number(((x + 0.5) * CELL_LON).toFixed(4))];
}

// The current hour's reading from a stored forecast row:
// { t (epoch of that hour), aqi, pm } or null if the row doesn't cover now.
export function reading(row, now) {
  if (!row) return null;
  const i = Math.floor((now - row.start) / 3600);
  if (i < 0 || i >= row.aqi.length) return null;
  const aqi = row.aqi[i], pm = row.pm[i];
  if (aqi == null) return null;
  return { t: row.start + i * 3600, aqi, pm };
}

// Exactly 0 is a model outage, not clean air (CAMS Europe, Dec 2026).
export function zero(r) {
  return r.aqi === 0 && (r.pm == null || r.pm === 0);
}

// One Open-Meteo request for a cell: hourly us_aqi and pm2_5 from 00:00 UTC
// today, 3 days. Returns a row { start, aqi[], pm[], g } or throws.
export async function fetchCell(y, x, global, fetchFn = fetch) {
  const [lat, lon] = center(y, x);
  const q = new URLSearchParams({
    latitude: lat, longitude: lon, hourly: "us_aqi,pm2_5",
    forecast_days: "3", timezone: "GMT", timeformat: "unixtime",
  });
  if (global) q.set("domains", "cams_global");
  const res = await fetchFn(OM_URL + "?" + q, { headers: { "user-agent": UA } });
  if (!res.ok) throw new Error("Open-Meteo: HTTP " + res.status);
  const d = await res.json();
  const h = d && d.hourly;
  if (!h || !Array.isArray(h.time) || !h.time.length || !Array.isArray(h.us_aqi)) {
    throw new Error("Open-Meteo: no hourly data");
  }
  return { start: h.time[0], aqi: h.us_aqi, pm: h.pm2_5 || [], g: global ? 1 : 0 };
}

async function setup(db) {
  if (ready) return;
  await db.prepare(
    "CREATE TABLE IF NOT EXISTS om (cell TEXT PRIMARY KEY, fetched INTEGER, start INTEGER, aqi TEXT, pm TEXT, g INTEGER)"
  ).run();
  ready = true;
}

async function load(db, key) {
  const m = mem.get(key);
  if (m) return m;
  const r = await db.prepare("SELECT fetched, start, aqi, pm, g FROM om WHERE cell = ?").bind(key).first();
  if (!r) return null;
  const row = { fetched: r.fetched, start: r.start, aqi: JSON.parse(r.aqi), pm: JSON.parse(r.pm), g: r.g };
  mem.set(key, row);
  return row;
}

async function save(db, key, row) {
  await db.prepare("INSERT OR REPLACE INTO om (cell, fetched, start, aqi, pm, g) VALUES (?, ?, ?, ?, ?, ?)")
    .bind(key, row.fetched, row.start, JSON.stringify(row.aqi), JSON.stringify(row.pm), row.g).run();
  mem.set(key, row);
}

// Fetches today (UTC) across all cells, to stay under Open-Meteo's free limit.
async function fetchedToday(db, now) {
  const day = now - (now % 86400);
  const r = await db.prepare("SELECT COUNT(*) AS n FROM om WHERE fetched >= ?").bind(day).first();
  return r ? r.n : 0;
}

// The answer for /v1/om: { t, aqi, pm } or { e: "noest" | "busy" | "upstream" }.
export async function estimate(db, y, x, now, fetchFn = fetch) {
  await setup(db);
  const key = y + "," + x;
  let row = await load(db, key);
  let r = reading(row, now);
  const fresh = row && now - row.fetched < REFRESH;
  // A cached zero from the default model: ask the global one, even if fresh.
  if (r && fresh && !(zero(r) && !row.g)) return zero(r) ? { e: "noest" } : r;

  if ((await fetchedToday(db, now)) >= DAILY_CAP) {
    return r && !zero(r) ? r : { e: "busy" };   // keep serving an older forecast
  }
  try {
    row = { ...(await fetchCell(y, x, false, fetchFn)), fetched: now };
    r = reading(row, now);
    if (r && zero(r)) {
      row = { ...(await fetchCell(y, x, true, fetchFn)), fetched: now };
      r = reading(row, now);
    }
  } catch (e) {
    console.log("Open-Meteo " + key + ": " + e);
    const old = reading(await load(db, key), now);
    return old && !zero(old) ? old : { e: "upstream" };
  }
  await save(db, key, row);
  if (!r) return { e: "upstream" };
  return zero(r) ? { e: "noest" } : r;
}
