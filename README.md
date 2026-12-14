# AQI Near Me (Connect IQ widget + glance)

Shows the current US AQI near you, using the worst pollutant from AirNow. It falls back to an Open-Meteo **estimate** (from a forecast, not a monitor) when AirNow can't be used.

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
- **Use Open-Meteo estimate**: fallback when AirNow can't be used, on by default.

## How it works
- `AqiService.mc`: the background service. It runs on an hourly temporal event and never starts GPS.
  - Location: the **freshest** of the activity location, the last known position (`Position.getInfo`), the phone's weather observation location and the last location the foreground cached. Each one carries a timestamp, and the newest wins.
  - It keeps only a few fields, including the location it used and when that fix was taken, and returns them with `Background.exit()`.
- `AqiApp.onBackgroundData`: the foreground saves the result to `Application.Storage`.
- `Sched.onOpen`: when the glance or widget opens, it caches your location and asks for a refresh (a one-shot event, no sooner than 5 minutes after the last one) if any of these is true:
  - the last fetch is more than 60 minutes old, or a failure is more than 5 minutes old;
  - you are more than 40 km (about 25 miles) from where the shown reading was fetched for;
  - the reading's location is more than 2 hours old and a newer one is available.
- `Store.state`: when something is wrong with the shown reading, the glance and widget say one of two things:
  - **Updating** (blue) when a refresh is pending (requested less than 15 minutes ago), the phone is connected, and retrying could help. The number keeps its color.
  - **Stale: <reason>** (amber, gray number) otherwise, including when the refresh fails. The reasons are moved, old location, old data (observation more than 2 hours old), no phone, no location, no API key, bad API key, HTTP nnn, no monitors, and timeout.
  - With no data at all, it shows a setup hint.
- Labels (full view, top to bottom): place, number, category, `US AQI · <pollutant>`, then
  - AirNow: `40m ago · <reporting agency>` and `AirNow · preliminary` (AirNow data use guidelines);
  - Open-Meteo: `40m ago` and `Open-Meteo · estimate`. Open-Meteo has no place names, so the place is the first of these within 40 km: the phone's weather location name, then the area of the last AirNow reading; else coordinates (`40.0°N 75.2°W`). Garmin has deprecated the weather name field and the simulator returns null for it.
  - The glance's last line ends in `· prelim.` or `· estimate`.
- Storage is compared by timestamp and never relies on `deleteValue`. `onBackgroundData` can run in a separate app instance, and in the simulator a running glance still saw keys that instance had deleted.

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
Or, with your AirNow key built in (so it survives reloads):
```bash
scripts/sim.sh            # or: scripts/sim.sh fr265s
```
Paste your key into `local/apikey.txt` first. Git ignores `local/`, and the key goes only into `local/gen/` and `bin/AqiWidget-sim-<device>.prg`, which are ignored too. Store builds use `monkey.jungle` and never contain the key.

The `-a` part sends the settings definition. Without it, **File → Edit Persistent Storage → Edit Application.Properties** says "No settings file found".
- **Settings → Set Position** and **Settings → Set Weather** give fake location and weather. Use US points only (AirNow covers the US), for example 40.5, -80.0 near Pittsburgh.
- **Simulation → Background Events → Temporal Event** runs a fetch. The first one after loading the app sometimes doesn't come back; fire it again.
- **Settings → Connection Type → BLE → Not Connected** tests the "no phone" state.
- **File → Edit Persistent Storage → Edit Application.Properties** sets the API key. A value saved there overrides the one `scripts/sim.sh` builds in.

## Side-load to the watch
1. Build for your exact model (`-d fr265` or `-d fr265s`).
2. Connect the watch with USB. On a Mac you need **Android File Transfer** or **OpenMTP**, because the watch uses MTP.
3. Copy `bin/AqiWidget.prg` to `GARMIN/APPS/` on the watch, then unplug.
4. Side-loaded apps get **no settings page** in the phone app. To set the key, either build once with a temporary default in `properties.xml` (don't commit it), or rely on the Open-Meteo estimate.
