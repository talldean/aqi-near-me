// node test/test.mjs <reportingarea.dat>
// Checks parse() on a real AirNow file and, for many random points, that the
// cell answer always contains the area the watch would pick by brute force.
import { readFileSync } from "node:fs";
import { parse, cell, km, actionDays, CELL_LAT, CELL_LON, LIMIT_KM } from "../src/airnow.js";

const text = readFileSync(process.argv[2], "latin1");
let t0 = performance.now();
for (let i = 0; i < 20; i++) parse(text);
const parseMs = (performance.now() - t0) / 20;
const areas = parse(text);
const stored = JSON.stringify({ t: 0, a: areas }).length;
console.log(`areas: ${areas.length}, parse: ${parseMs.toFixed(1)} ms, stored JSON: ${(stored / 1024).toFixed(0)} KB`);
for (const a of areas) {
  if (!(Number.isInteger(a[3]) && a[3] >= 0 && a[5] > 1.7e9 && a[6])) throw new Error("bad row " + JSON.stringify(a));
}
console.log("sample:", JSON.stringify(areas.find(a => a[0] === "Pittsburgh") || areas[0]));
let withFc = 0, two = 0, fcActions = 0;
for (const a of areas) {
  if (!Array.isArray(a[7])) throw new Error("no forecast field " + JSON.stringify(a));
  for (const [d, c, p, n, act] of a[7]) {
    if (!(d > 20200101 && c >= 1 && c <= 6 && typeof p === "string" && p && (n === null || Number.isInteger(n))
          && (act === 0 || act === 1))) throw new Error("bad forecast " + JSON.stringify(a));
    if (act) fcActions++;
  }
  if (a[7].length) withFc++;
  if (a[7].length === 2) two++;
}
console.log(`forecasts: ${withFc} areas have one, ${two} have today and tomorrow, ${fcActions} Action Days`);
const byCount = {};
for (const a of areas) {
  const ps = a[8];
  if (!Array.isArray(ps) || !ps.length) throw new Error("no pollutants field " + JSON.stringify(a));
  if (ps[0][0] !== a[4] || ps[0][1] !== a[3]) throw new Error("first pollutant isn't the shown one " + JSON.stringify(a));
  for (let i = 0; i < ps.length; i++) {
    if (!(typeof ps[i][0] === "string" && Number.isInteger(ps[i][1]) && ps[i][1] >= 0)) throw new Error("bad pollutant " + JSON.stringify(a));
    if (i && ps[i][1] > ps[i - 1][1]) throw new Error("pollutants not highest first " + JSON.stringify(a));
  }
  byCount[ps.length] = (byCount[ps.length] || 0) + 1;
}
console.log("areas by number of pollutants:", JSON.stringify(byCount));

function nearest(lat, lon) {
  let best = null, bd = LIMIT_KM;
  for (const a of areas) { const d = km(lat, lon, a[1], a[2]); if (d < bd) { bd = d; best = a; } }
  return best;
}
const boxes = [[24.5, 49.5, -125, -66.9], [51, 71, -170, -130], [18.9, 22.3, -160.3, -154.8], [17.9, 18.6, -67.3, -65.2]];
let n = 0, misses = 0, maxC = 0, sumC = 0, maxBytes = 0, cellMs = 0;
for (const [la0, la1, lo0, lo1] of boxes) {
  for (let i = 0; i < 5000; i++) {
    const lat = la0 + Math.random() * (la1 - la0), lon = lo0 + Math.random() * (lo1 - lo0);
    const y = Math.floor(lat / CELL_LAT), x = Math.floor(lon / CELL_LON);
    t0 = performance.now();
    const c = cell(areas, y, x);
    cellMs += performance.now() - t0;
    const want = nearest(lat, lon);
    if (want && !c.includes(want)) { misses++; if (misses < 5) console.log("MISS", lat, lon, want[0]); }
    n++; sumC += c.length; maxC = Math.max(maxC, c.length);
    maxBytes = Math.max(maxBytes, JSON.stringify({ t: 0, a: c }).length);
  }
}
console.log(`points: ${n}, misses: ${misses}, candidates per cell: avg ${(sumC / n).toFixed(1)}, max ${maxC}, ` +
  `largest reply ${maxBytes} bytes, cell(): ${(cellMs / n).toFixed(2)} ms`);
if (misses) process.exit(1);

const ad = actionDays(text);
for (const [k, issued, p] of ad) {
  if (!/^.+\|[A-Z]{2}\|20\d{6}$/.test(k) || !(issued > 20200101) || !p) throw new Error("bad Action Day " + JSON.stringify([k, issued, p]));
}
console.log(`Action Days: ${ad.length}`, JSON.stringify(ad.slice(0, 3)));
