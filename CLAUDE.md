# AQI Near Me — Connect IQ widget + glance

Garmin Connect IQ widget (with glance) for round Garmin watches with API 5.0+ (70 devices, see `manifest.xml`; developed on the Forerunner 265) that shows the current US AQI near the wearer. The data comes from AirNow, with an Open-Meteo "estimate" fallback. Build, simulator and side-load steps are in [README.md](README.md). The goal is eventual publication on the Garmin Connect IQ store.

## Data use rules (AirNow)

Any change to how AirNow data is fetched, shown, labeled or published must follow the
**[AirNow Data Exchange Guidelines](airnow-data-use-guidelines.md)** (August 2025; formerly "Data Use Guidelines"). For this widget that means:

- **Show values as received.** Display the AQI from AirNow's file (passed on by the server) unchanged. Never smooth, round, average or otherwise alter AirNow values.
- **Use the official AQI colors.** Use the EPA RGB values from the AQI Technical Assistance Document:
  - Good `00E400`
  - Moderate `FFFF00`
  - USG `FF7E00`
  - Unhealthy `FF0000`
  - Very Unhealthy `8F3F97`
  - Hazardous `7E0023`
- **Mark the data as preliminary.** Any display of AirNow observations must say so.
- **Credit the source.** Credit the reporting agency (the response's `reportingAgency` field) and the EPA AirNow program in the app and the store listing.
- **Alerts use the same values and labels.** The AQI Alert shows the fetched number unchanged and says `AirNow · preliminary` or `Open-Meteo · estimate`.
- **Keep data current.** Don't extend refresh intervals in ways that leave users seeing stale data without warning. The STALE badge exists for this.
- **Before store release,** notify the relevant agencies and the EPA AirNow program that the product relies on their data, and keep the developer's contact details current with AirNow. For AirNow, that means emailing the signed agreement form at the end of the guidelines to dmc@airnowtech.org (cc white.johne@epa.gov). The guidelines don't say how to notify the individual agencies; this app is nationwide, so ask the DMC how they want that done. The developer sends these emails, not Claude.
- **Keep Open-Meteo separate.** Open-Meteo data is not AirNow data. It must stay labeled "estimate" (the user chose this over "model estimate", which reads as jargon) and must never be presented as AirNow.

## Project facts

- **AirNow data:** the server in `server/` (a Cloudflare Worker) reads AirNow's public `reportingarea.dat` file every 15 minutes; no API key anywhere. The watch sends only its grid cell (about 14 miles) and picks the nearest area itself. The cell size and the 80 km limit must match in `server/src/airnow.js` and `source/AqiService.mc`. The developer deploys the server from their own Cloudflare account; see `server/README.md`.
- **Build:** Connect IQ SDK 9.3.1. Java comes from Homebrew `openjdk@17`, so prepend `/opt/homebrew/opt/openjdk@17/bin` to PATH.
- **Signing key:** `~/Garmin/developer_key.der`. Never commit it, and store updates must use this same key.
- **Repo:** this git repo uses the SHA-256 object format. It lives on GitHub at talldean/aqi-near-me and is public. Never commit secrets, personal contact details or local paths. No license yet: all rights reserved.
