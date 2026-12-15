Open-Meteo — air quality data: licence, terms and credits

The app's fallback estimate comes from the Open-Meteo Air Quality API, which serves Copernicus Atmosphere Monitoring Service (CAMS) forecasts. These notes summarize the rules that apply; the source pages are the authority. Read 2026-12-15:

- Licence: https://open-meteo.com/en/licence
- Terms: https://open-meteo.com/en/terms
- Air Quality API (data sources, citation): https://open-meteo.com/en/docs/air-quality-api

## Licence
- Open-Meteo's API data are offered under **Creative Commons Attribution 4.0 International (CC BY 4.0)**: https://creativecommons.org/licenses/by/4.0/
- CC BY 4.0 lets anyone copy, show and adapt the data, for any purpose, on three conditions: give appropriate credit, link to the licence, and say if changes were made.
- Open-Meteo asks for a link next to wherever its data is shown, for example "Weather data by Open-Meteo.com" linking to https://open-meteo.com/.
- The air quality data itself is CAMS data, under the licence to use Copernicus Products (linked from Open-Meteo's licence page). The air quality page says all users "must provide a clear attribution to" the CAMS data provider as well as a reference to Open-Meteo. ECMWF's CAMS documentation asks for clear and visible attribution to the Copernicus programme.
- Open-Meteo's own source code is AGPLv3; that applies to its software, not to apps that call the API.

## Free API terms
- Free for **non-commercial** use only. Open-Meteo's examples of non-commercial: private or non-profit websites or apps without subscriptions or advertising (a tip jar is fine). Apps with subscriptions or ads need a paid plan.
- Limits: fewer than 10,000 calls a day, 5,000 an hour and 600 a minute (300,000 a month), applied by IP address and application.
- No warranty: Open-Meteo takes no responsibility for inaccuracies or omissions in the data.
- Open-Meteo may block applications or IP addresses that misuse the service.

## Data sources
- CAMS European air quality forecast: about 11 km (0.1°), hourly, 4 days ahead, updated daily.
- CAMS global atmospheric composition forecast: about 45 km (0.4°), 3-hourly, 5 days ahead, updated twice a day.
- By default Open-Meteo picks the European model inside Europe and the global one elsewhere. The two are not coupled and can differ.

## How AQI Near Me complies
- **Non-commercial:** the app is free, with no ads, subscriptions or accounts.
- **Rate limits:** by default each watch fetches about once an hour (24 calls a day), through its own phone, so each user's IP address stays far below the limits. With "Never send my location to a third party", the app's server (one Cloudflare account, so one shared limit) asks Open-Meteo instead: once per grid cell per 6 hours (at most 4 calls a cell a day, twice that when the global model is asked after a 0), and it stops at 8,000 fetches a day, below the 10,000 limit (server/src/om.js).
- **Credit on the watch:** Open-Meteo readings show `Open-Meteo · estimate` (the glance: `· estimate`). A watch can't show links, and there's no room for the full credit there.
- **Full credit:** in the README ("Data and credits") and the store listing ("DATA AND CREDITS"): Open-Meteo with its link, the CC BY 4.0 licence with its link, and CAMS / the Copernicus programme.
- **Changes to the data:** none to the values. The app shows `us_aqi` and `pm2_5` as received (PM2.5 rounded to whole µg/m³); one watch-face complication shortens the label to `PM2.5`. A reading of exactly 0 is treated as a model outage and the app asks the global model instead (`domains=cams_global`); see DEVELOPMENT.md.
- **Labeled as an estimate**, from a forecast model, not a monitor, and kept apart from AirNow data.

## Not yet checked
- The exact acknowledgement wording that the licence to use Copernicus Products asks for (from the Atmosphere Data Store). ECMWF's "How to acknowledge, cite and refer to" page for CAMS was not reachable on 2026-12-15. Read it before a wider (outside North America) release, and update the credits if it asks for specific wording.
