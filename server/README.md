# AQI Near Me server

A Cloudflare Worker that passes AirNow's current readings to the watch, so nobody needs an AirNow API key.

- **Every 15 minutes** (at :13, :28, :43 and :58; AirNow usually updates the file at :25 and :55, so a late update is picked up within 15 minutes) it downloads AirNow's public [`reportingarea.dat`](https://files.airnowtech.org/airnow/today/reportingarea.dat) and keeps each US reporting area's current reading in KV: the pollutant with the highest AQI, the AQI exactly as received, the observation time and the reporting agency. It also keeps the area's AirNow forecast for the day of that reading and the next day: the worst category (1 Good to 6 Hazardous) of any pollutant forecast for each day, that pollutant, its forecast AQI when AirNow gives one, and whether the day is an Action Day. About two-thirds of monitored areas have one; forecasts use a partly different list of areas.
- **`GET /v1/cell?y=<int>&x=<int>`** returns the areas a watch in that grid cell (0.2° latitude × 0.25° longitude, about 14 miles a side) could be nearest to, within 80 km: `{"t": file time, "a": [[name, lat, lon, aqi, pollutant, observed epoch, agency, forecast, pollutants], ...]}`, where forecast is `[[yyyymmdd, category, pollutant, aqi or null, actionDay 0/1], ...]` (or `[]`; builds before the second page read only the first two items of each day) and pollutants is every pollutant's current AQI for the area, `[[pollutant, aqi], ...]`, highest first (the shown one first), as received. The watch picks the nearest one itself; its location never leaves the watch. Watches on v1.2.0 read only the first seven fields, and later ones the first eight; new fields only ever go at the end.
- **`GET /v1/om?y=<int>&x=<int>`** (`src/om.js`), for watches set to "Never send my location to a third party": the Open-Meteo estimate for the same grid cell, `{"t": epoch of the hour, "aqi": US AQI, "pm": PM2.5 µg/m³}`, as received. On a miss the server asks Open-Meteo for the cell's center (hourly `us_aqi,pm2_5`, 3 days, from 00:00 UTC) and keeps the answer in D1 for 6 hours (the CAMS models run once or twice a day); each request reads the current hour. A current hour of exactly 0 (AQI 0, PM2.5 0.0) is a model outage: it asks again with `domains=cams_global`, and if that's 0 too answers `{"e":"noest"}` (HTTP 200). Open-Meteo failing: an older stored forecast if it still covers the hour, else `{"e":"upstream"}` (HTTP 503). At most 8,000 Open-Meteo fetches a day (its free limit is 10,000 per account): past that, `{"e":"busy"}` (HTTP 503). Open-Meteo sees only Cloudflare and cell centers. Data: Open-Meteo.com (CC BY 4.0), CAMS; see [../open-meteo-data-use-guidelines.md](../open-meteo-data-use-guidelines.md).
- **`GET /v1/wait?s=<seconds>`** answers `ok` after `s` seconds, at most 5 (`WAIT_MAX`). The watch's background service uses it to wait about 10 seconds after an AQI Alert before it exits (a notification sent just before exit can be lost on a Forerunner 265, and a background service can't sleep). Waiting uses no CPU time. Test: `npm run test:wait`.
- The free Workers plan allows 100,000 requests a day, about 4,000 watches at one request an hour.

Data: U.S. EPA AirNow and the agencies that report to it. AirNow data are preliminary. See [../airnow-data-use-guidelines.md](../airnow-data-use-guidelines.md).

## Test locally
```bash
npm install
npm test -- /path/to/reportingarea.dat   # parse a real file and check 20,000 random points
npm run test:om                          # the Open-Meteo cache (offline, made-up answers)
npm run dev                              # local server at http://localhost:8787
curl "http://localhost:8787/__scheduled?cron=13,28,43,58+*+*+*+*"   # run the download once
curl "http://localhost:8787/v1/cell?y=202&x=-320"             # Pittsburgh's cell
curl "http://localhost:8787/v1/om?y=244&x=9"                  # Open-Meteo estimate, Paris's cell (local D1)
```

## Deploy (developer's Cloudflare account)
1. `npm install`
2. `npx wrangler login` opens the browser to sign in to Cloudflare.
3. `npx wrangler kv namespace create AQ`, then put the `id` it prints into `wrangler.toml`.
   `npx wrangler d1 create aqi-near-me`, then put the `database_id` it prints into `wrangler.toml`. The `om` table creates itself on first use.
4. `npm run deploy`. It prints the Worker's address, `https://aqi-near-me.<your-subdomain>.workers.dev`.
5. Put that address plus `/v1/cell` in `Server.URL` in `source/AqiService.mc`, and rebuild the app.
6. The first download runs at the next :13, :28, :43 or :58. Until then `/v1/cell` answers `{"e":"nodata"}` (HTTP 503).

## Action Day log
To learn whether AirNow's Action Days are announced ahead of time or the same day, each run that finds a new one records it in KV under `actiondays`: `{"area|state|yyyymmdd": [first seen (the file's time, epoch seconds), issued yyyymmdd, pollutant], ...}`. It writes only when a new Action Day appears, drops days more than 45 days back, and keeps at most 2,000 entries (about 110 KB), dropping the ones first seen longest ago. Read it with:

```bash
npx wrangler kv key get --binding AQ --remote actiondays
```
