// Offline tests for src/om.js: an in-memory stand-in for D1 and made-up
// Open-Meteo answers. Run: node test/om.mjs
import assert from "node:assert/strict";
import { estimate, center } from "../src/om.js";

const rows = new Map();
const db = { prepare(sql) { let args = []; return {
  bind(...a) { args = a; return this; },
  async run() {
    if (sql.startsWith("INSERT")) { const [k, f, s, a, p, g] = args; rows.set(k, { fetched: f, start: s, aqi: a, pm: p, g }); }
    return {};
  },
  async first() {
    if (sql.startsWith("SELECT COUNT")) return { n: [...rows.values()].filter((r) => r.fetched >= args[0]).length };
    return rows.get(args[0]) || null;
  } }; } };

const now = Math.floor(Date.now() / 1000), start = now - (now % 86400);
const hours = (v) => ({ time: Array.from({ length: 72 }, (_, i) => start + i * 3600),
  us_aqi: Array(72).fill(v), pm2_5: Array(72).fill(v / 10) });
let calls = [];
const fake = (autoV, globalV, status = 200) => async (u) => {
  const g = u.includes("cams_global"); calls.push(g ? "global" : "auto");
  return { ok: status === 200, status, json: async () => ({ hourly: hours(g ? globalV : autoV) }) };
};
const hour = now - (now % 3600);

assert.deepEqual(center(244, 9), [48.9, 2.375]);
assert.deepEqual(center(-170, 604), [-33.9, 151.125]);

calls = [];
assert.deepEqual(await estimate(db, 1, 1, now, fake(42, 0)), { t: hour, aqi: 42, pm: 4.2 });
assert.deepEqual(calls, ["auto"]);
calls = [];
assert.deepEqual(await estimate(db, 1, 1, now + 600, fake(99, 99)), { t: hour, aqi: 42, pm: 4.2 }, "cached");
assert.deepEqual(calls, []);
calls = [];
assert.equal((await estimate(db, 1, 1, now + 7 * 3600, fake(55, 0))).aqi, 55, "refetched after 6 h");
assert.deepEqual(calls, ["auto"]);

calls = [];
assert.equal((await estimate(db, 2, 2, now, fake(0, 49))).aqi, 49, "0 from the default model: the global one");
assert.deepEqual(calls, ["auto", "global"]);
calls = [];
assert.deepEqual(await estimate(db, 3, 3, now, fake(0, 0)), { e: "noest" });
assert.deepEqual(await estimate(db, 3, 3, now + 60, fake(0, 0)), { e: "noest" }, "cached noest");
assert.deepEqual(calls, ["auto", "global"]);

assert.deepEqual(await estimate(db, 4, 4, now, fake(0, 0, 500)), { e: "upstream" });
assert.equal((await estimate(db, 1, 1, now + 14 * 3600, fake(0, 0, 500))).aqi, 55, "older forecast while Open-Meteo is down");
console.log("om.js: all tests passed");
