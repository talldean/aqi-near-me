# AQI Near Me server

A Cloudflare Worker that passes AirNow's current readings to the watch, so nobody needs an AirNow API key.

- **Every 15 minutes** (at :13, :28, :43 and :58; AirNow usually updates the file at :25 and :55, so a late update is picked up within 15 minutes) it downloads AirNow's public [`reportingarea.dat`](https://files.airnowtech.org/airnow/today/reportingarea.dat) and keeps each US reporting area's current reading in KV: the pollutant with the highest AQI, the AQI exactly as received, the observation time and the reporting agency. It also keeps the area's AirNow forecast for the day of that reading and the next day: the worst category (1 Good to 6 Hazardous) of any pollutant forecast for each day, that pollutant, its forecast AQI when AirNow gives one, and whether the day is an Action Day. About two-thirds of monitored areas have one; forecasts use a partly different list of areas.
- **`GET /v1/cell?y=<int>&x=<int>`** returns the areas a watch in that grid cell (0.2° latitude × 0.25° longitude, about 14 miles a side) could be nearest to, within 80 km: `{"t": file time, "a": [[name, lat, lon, aqi, pollutant, observed epoch, agency, forecast, pollutants], ...]}`, where forecast is `[[yyyymmdd, category, pollutant, aqi or null, actionDay 0/1], ...]` (or `[]`; builds before the second page read only the first two items of each day) and pollutants is every pollutant's current AQI for the area, `[[pollutant, aqi], ...]`, highest first (the shown one first), as received. The watch picks the nearest one itself; its location never leaves the watch. Watches on v1.2.0 read only the first seven fields, and later ones the first eight; new fields only ever go at the end.
- The free Workers plan allows 100,000 requests a day, about 4,000 watches at one request an hour.

Data: U.S. EPA AirNow and the agencies that report to it. AirNow data are preliminary. See [../airnow-data-use-guidelines.md](../airnow-data-use-guidelines.md).

## Test locally
```bash
npm install
npm test -- /path/to/reportingarea.dat   # parse a real file and check 20,000 random points
npm run dev                              # local server at http://localhost:8787
curl "http://localhost:8787/__scheduled?cron=13,28,43,58+*+*+*+*"   # run the download once
curl "http://localhost:8787/v1/cell?y=202&x=-320"             # Pittsburgh's cell
```

## Deploy (developer's Cloudflare account)
1. `npm install`
2. `npx wrangler login` opens the browser to sign in to Cloudflare.
3. `npx wrangler kv namespace create AQ`, then put the `id` it prints into `wrangler.toml`.
4. `npm run deploy`. It prints the Worker's address, `https://aqi-near-me.<your-subdomain>.workers.dev`.
5. Put that address plus `/v1/cell` in `Server.URL` in `source/AqiService.mc`, and rebuild the app.
6. The first download runs at the next :13, :28, :43 or :58. Until then `/v1/cell` answers `{"e":"nodata"}` (HTTP 503).

## Action Day log
To learn whether AirNow's Action Days are announced ahead of time or the same day, each run that finds a new one records it in KV under `actiondays`: `{"area|state|yyyymmdd": [first seen (the file's time, epoch seconds), issued yyyymmdd, pollutant], ...}`. It writes only when a new Action Day appears, and drops days more than 45 days back. Read it with:

```bash
npx wrangler kv key get --binding AQ --remote actiondays
```
