# AQI Near Me (Connect IQ widget + glance)

Shows the current US AQI near you, using the worst pollutant from AirNow. It falls back to an Open-Meteo **model estimate** when AirNow can't be used.

Targets: Forerunner 265 / 265S (`fr265`, `fr265s`). `minApiLevel` is 3.2 (Weather module). Optional APIs are guarded with `has`.

## Data
- **AirNow**: `https://www.airnowapi.org/aq/observation/current/ziplatlong/?format=application/json&latitude=..&longitude=..&API_KEY=..`
  - This is the 2026 service. The old `/aq/observation/latLong/current/` was retired on 2026-09-30.
  - The new response is a flat camelCase array: `dateObserved` ("YYYY-MM-DD"), `hourObserved` ("HH:00"), `localTimeZone` (follows DST, for example "PDT"), `reportingAreaName` (may be null), `siteName`, `parameterName` ("PM2.5" / "OZONE" / "PM10"), `nowcastAQI` (may be null or -1), and `aqiCategoryName`.
  - There is no category number, so the category is computed from the AQI.
  - `distance` is ignored. The server uses 50 miles.
  - "No monitors in range" comes back as HTTP 200 with `{"WebServiceError":[...]}`.
- **Open-Meteo** (optional, no key): `https://air-quality-api.open-meteo.com/v1/air-quality?current=us_aqi,pm2_5&timezone=GMT`

## Settings (in the Connect IQ / Garmin Connect phone app)
- **AirNow API key**: get a free key at https://docs.airnowapi.org/. It is never hardcoded.
- **Use model estimate**: Open-Meteo fallback, on by default.

## How it works
- `AqiService.mc`: the background service. It runs on an hourly temporal event and never starts GPS.
  - Location comes from, in order: the activity location, then the phone's weather location, then the last location the foreground cached.
  - It keeps only a few fields and returns them with `Background.exit()`.
- `AqiApp.onBackgroundData`: the foreground saves the result to `Application.Storage`.
- `Sched.onOpen`: when the glance or widget opens, it caches your location. If the last fetch is more than 60 minutes old (or a failure is more than 5 minutes old), it registers a one-shot event, no sooner than 5 minutes after the last one.
- `Store.state`: the data is **stale** if the observation is more than 2 hours old, or if the latest fetch failed. The number turns gray and a `STALE: <reason>` badge appears. The reasons are no phone, no location, no API key, bad API key, HTTP nnn, no monitors, and timeout. With no data at all, it shows a setup hint.

## Build
```bash
export PATH="/opt/homebrew/opt/openjdk@17/bin:$PATH"
SDK="$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)"
"$SDK/bin/monkeyc" -d fr265 -f monkey.jungle -o bin/AqiWidget.prg -y ~/Garmin/developer_key.der
```
The signing key is `~/Garmin/developer_key.der`. **Back it up.** Store updates must be signed with the same key.

## Simulator
```bash
"$SDK/bin/connectiq" &          # start the simulator
"$SDK/bin/monkeydo" bin/AqiWidget.prg fr265 -a "bin/AqiWidget-settings.json:GARMIN/Settings/AQIWIDGET-settings.json"
```
The `-a` part sends the settings definition. Without it, **File → Edit Persistent Storage → Edit Application.Properties** says "No settings file found".
- **Settings → Set Position** and **Settings → Set Weather** give fake location and weather.
- **Settings → Connection Type → BLE → Not Connected** tests the "no phone" state.
- **File → Edit Persistent Storage → Edit Application.Properties** sets the API key.
- **Simulation → Background Events → Temporal Event** forces a fetch.

## Side-load to the watch
1. Build for your exact model (`-d fr265` or `-d fr265s`).
2. Connect the watch with USB. On a Mac you need **Android File Transfer** or **OpenMTP**, because the watch uses MTP.
3. Copy `bin/AqiWidget.prg` to `GARMIN/APPS/` on the watch, then unplug.
4. Side-loaded apps get **no settings page** in the phone app. To set the key, either build once with a temporary default in `properties.xml` (don't commit it), or rely on the model-estimate fallback.
