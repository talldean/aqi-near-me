// Pure helpers for the AQI Near Me server: read AirNow's public
// reportingarea.dat file, and pick the reporting areas a watch in one grid
// cell might be nearest to. No Cloudflare APIs here, so Node can test it.

export const FILE_URL = "https://files.airnowtech.org/airnow/today/reportingarea.dat";

// Grid cell: 0.2° of latitude by 0.25° of longitude, about 14 miles a side in
// the lower 48. The watch sends only its cell, never its location.
// Must match the watch (source/AqiService.mc).
export const CELL_LAT = 0.2;
export const CELL_LON = 0.25;

// The watch ignores areas farther than this (Loc.MOVED_KM * 2, source/Shared.mc).
export const LIMIT_KM = 80;

// Same distance formula as the watch (Loc.km): equirectangular.
export function km(lat1, lon1, lat2, lon2) {
  const x = (lon2 - lon1) * Math.cos(((lat1 + lat2) / 2) * Math.PI / 180) * 111.32;
  const y = (lat2 - lat1) * 110.57;
  return Math.sqrt(x * x + y * y);
}

// UTC offsets of the time zone labels AirNow uses. "AKT" carries no
// standard/daylight marker, so it follows the US daylight-saving dates.
const TZ = { UTC: 0, GMT: 0, HST: -10, AKST: -9, AKDT: -8, PST: -8, PDT: -7, MST: -7, MDT: -6,
  CST: -6, CDT: -5, EST: -5, EDT: -4, AST: -4, ADT: -3, SST: -11, CHST: 10 };

function usDaylight(y, m, d) {
  // second Sunday of March to first Sunday of November
  const sun = (month, nth) => { const first = new Date(Date.UTC(y, month, 1)).getUTCDay(); return 1 + ((7 - first) % 7) + 7 * (nth - 1); };
  const t = m * 100 + d;
  return t >= 200 + sun(2, 2) && t < 1000 + sun(10, 1);
}

// "12/14/26" -> 20261214, or null
function ymd(date) {
  const dm = /^(\d{1,2})\/(\d{1,2})\/(\d{2})$/.exec(date);
  return dm ? (2000 + Number(dm[3])) * 10000 + Number(dm[1]) * 100 + Number(dm[2]) : null;
}

// AQI category, 1 Good to 6 Hazardous: from the number if there is one (as
// EPA defines the bands), else from AirNow's category name.
const CATS = ["Good", "Moderate", "Unhealthy for Sensitive Groups", "Unhealthy", "Very Unhealthy", "Hazardous"];
function category(aqi, name) {
  if (/^\d+$/.test(aqi)) {
    const a = Number(aqi);
    return a <= 50 ? 1 : a <= 100 ? 2 : a <= 150 ? 3 : a <= 200 ? 4 : a <= 300 ? 5 : 6;
  }
  const i = CATS.indexOf(name.trim());
  return i < 0 ? null : i + 1;
}

// "12/14/26", "7:00", "HST" -> epoch seconds, or null
function obsTime(date, time, tz) {
  const dm = /^(\d{1,2})\/(\d{1,2})\/(\d{2})$/.exec(date);
  const tm = /^(\d{1,2}):00$/.exec(time);
  if (!dm || !tm) return null;
  const y = 2000 + Number(dm[3]), m = Number(dm[1]) - 1, d = Number(dm[2]);
  let off = TZ[tz];
  if (tz === "AKT") off = usDaylight(y, m, d) ? -8 : -9;
  if (off === undefined) return null;
  return Date.UTC(y, m, d, Number(tm[1])) / 1000 - off * 3600;
}

// reportingarea.dat, one row per area, pollutant and day:
// IssueDate|ValidDate|ValidTime|TimeZone|RecordSequence|DataType|PrimaryFlag|
// ReportingArea|StateCode|Latitude|Longitude|ParameterName|AQIValue|AQICategory|
// ActionDay|Discussion|ForecastSource
// Keeps the current observations (DataType "O") of US areas, one per area: the
// pollutant with the highest AQI, as the watch did with the AirNow API. The AQI
// is passed on exactly as received.
// Also the area's forecasts (DataType "F"): for each day, the worst category
// of any pollutant, that pollutant and its forecast AQI (AirNow gives a number
// for about 6 in 10; else null), and whether any of the area's forecasts that
// day is an Action Day. A forecast is for a whole day, with no time of day.
// Returns [[name, lat, lon, aqi, pollutant, observedEpoch, agency, forecast], ...]
// where forecast is [[yyyymmdd, category 1-6, pollutant, aqi|null, actionDay 0|1], ...]
// (watches before the alert-day screen read only the first two) for the day of the
// observation and the day after, when AirNow has them (else fewer, or []),
// and pollutants is every pollutant's current AQI for the area,
// [[pollutant, aqi], ...], highest first (the shown one first on a tie),
// each AQI exactly as received.
// The watch's v1.2.0 reads only the first 7 fields, and later ones 8.
export function parse(text) {
  const best = new Map();
  const fc = new Map(); // "name|state" -> Map(yyyymmdd -> worst category)
  const polls = new Map(); // area key -> Map(pollutant -> highest AQI)
  for (const line of text.split("\n")) {
    const f = line.split("|");
    if (f.length < 17 || f[8].trim() === "") continue;
    if (f[5] === "F") {
      const d = ymd(f[1]), c = category(f[12], f[13]);
      if (d === null || c === null) continue;
      const k = f[7] + "|" + f[8];
      let days = fc.get(k);
      if (!days) fc.set(k, days = new Map());
      const act = /^y/i.test(f[14].trim());
      const cur = days.get(d);
      if (!cur || c > cur[0]) {
        days.set(d, [c, f[11], /^\d+$/.test(f[12]) ? Number(f[12]) : null, act || (cur ? cur[3] : false)]);
      } else if (act) {
        cur[3] = true;
      }
      continue;
    }
    if (f[5] !== "O") continue;
    if (!/^\d+$/.test(f[12])) continue;
    const lat = Number(f[9]), lon = Number(f[10]);
    if (!Number.isFinite(lat) || !Number.isFinite(lon)) continue;
    const o = obsTime(f[1], f[2], f[3]);
    if (o === null) continue;
    const aqi = Number(f[12]);
    const key = f[7] + "|" + f[8] + "|" + f[9] + "|" + f[10];
    let ps = polls.get(key);
    if (!ps) polls.set(key, ps = new Map());
    if (!(ps.get(f[11]) >= aqi)) ps.set(f[11], aqi);
    const cur = best.get(key);
    if (cur && (cur[3] > aqi || (cur[3] === aqi && !(f[6] === "Y")))) continue;
    best.set(key, [f[7], lat, lon, aqi, f[11], o, f[16].trim(), ymd(f[1]), f[8], key]);
  }
  return [...best.values()].map(r => {
    const ps = [...polls.get(r[9])].sort((a, b) => b[1] - a[1] || (a[0] === r[4] ? -1 : b[0] === r[4] ? 1 : 0));
    const days = fc.get(r[0] + "|" + r[8]);
    const out = [];
    if (days && r[7] !== null) {
      for (const d of [...days.keys()].sort()) {
        const v = days.get(d);
        if (d >= r[7] && out.length < 2) out.push([d, v[0], v[1], v[2], v[3] ? 1 : 0]);
      }
    }
    return [r[0], r[1], r[2], r[3], r[4], r[5], r[6], out, ps];
  });
}

// Every Action Day in the file's forecasts, for the Action Day log:
// [["area|state|yyyymmdd", issued yyyymmdd, pollutant], ...], one per area and day.
export function actionDays(text) {
  const out = new Map();
  for (const line of text.split("\n")) {
    const f = line.split("|");
    if (f.length < 17 || f[5] !== "F" || !/^y/i.test(f[14].trim())) continue;
    const d = ymd(f[1]);
    if (d === null) continue;
    const k = f[7] + "|" + f[8] + "|" + d;
    if (!out.has(k)) out.set(k, [k, ymd(f[0]), f[11]]);
  }
  return [...out.values()];
}

// The areas that could be the nearest one, within LIMIT_KM, from some point
// in cell (y, x). Every point of the cell is no farther than `reach` from
// the area whose farthest cell corner is closest, so any area that's farther
// than that from the whole cell can never win.
export function cell(areas, y, x) {
  const lat0 = y * CELL_LAT, lat1 = lat0 + CELL_LAT;
  const lon0 = x * CELL_LON, lon1 = lon0 + CELL_LON;
  let reach = LIMIT_KM;
  for (const a of areas) {
    const far = Math.max(km(lat0, lon0, a[1], a[2]), km(lat0, lon1, a[1], a[2]),
                         km(lat1, lon0, a[1], a[2]), km(lat1, lon1, a[1], a[2]));
    if (far < reach) reach = far;
  }
  reach = reach * 1.02 + 1; // margin for the flat-earth formula
  return areas.filter(a => {
    const la = Math.min(Math.max(a[1], lat0), lat1);
    const lo = Math.min(Math.max(a[2], lon0), lon1);
    return km(la, lo, a[1], a[2]) <= reach;
  });
}
