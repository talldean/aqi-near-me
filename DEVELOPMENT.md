# Developing AQI Near Me

Notes for building, testing and changing the app. For what the app does, see the [README](README.md).

Targets: the 70 round watches with Connect IQ API 5.0 or newer (every current Forerunner, Fenix, Epix, Enduro, Venu, vivoactive, MARQ, Instinct AMOLED and more; see `manifest.xml`). `minApiLevel` is 5.0: API 3.x watches can't build an app that asks for the `Notifications` permission, which the AQI Alert needs. Venu 2 / 2S / 2 Plus and D2 Air X10 are API 5.0, so they get everything but the alert. Optional APIs are guarded with `has`. Simulator-checked screens: [screenshots/devices](screenshots/devices/README.md).

## Data sources
- **AirNow**, through this project's own server ([server/](server/README.md), a Cloudflare Worker). No API key is needed.
  - Every 15 minutes the server downloads AirNow's public file `https://files.airnowtech.org/airnow/today/reportingarea.dat` and keeps each US reporting area's current reading: the pollutant with the highest AQI, its AQI exactly as received, the observation time and the reporting agency.
  - The watch asks for its grid cell only (`GET /v1/cell?y=&x=`, 0.2° × 0.25°, about 14 miles a side) and gets back the few areas it could be nearest to: `{"t": file time, "a": [[name, lat, lon, aqi, pollutant, observed epoch, agency, forecast, pollutants], ...]}` (forecast and pollutants: see [server/](server/README.md); v1.2.0 reads only the first seven fields). It picks the nearest one within 80 km itself, so its location never leaves the watch.
  - No area within 80 km gives "no monitors" inside the US, and "outside" (shown as "outside US") elsewhere. `Loc.inUS` (`Shared.mc`) decides that from coarse outlines of the lower 48, Alaska, Hawaii and Puerto Rico / the Virgin Islands. They are accurate to a few km at border city pairs (El Paso / Juárez, Detroit / Windsor, Sault Ste. Marie, Port Huron / Sarnia, Brockville and others), checked against 76 cities on both sides. Either way the Open-Meteo estimate is tried next, if it's on.
  - **Canada and Mexico** get the Open-Meteo estimate only: AirNow's `reportingarea.dat` has no Canadian areas and only one Mexican area (Mexicali, forecast only). There, the estimate is the normal case, so with it on there's no Stale badge. If the estimate fails, its own error is shown (timeout, HTTP nnn) rather than "no monitors". With the estimate off, it's "Stale: outside US" (or "No data yet: outside US").
  - The AirNow request is still made everywhere. It's one small request an hour, and it's how border towns get a nearby US area's reading: Tijuana, Windsor, Sarnia and Niagara are within 80 km of US areas. Skipping it by the outline would lose those for little gain.
  - The reply's `t` is the time of AirNow's file. If it's more than 2 hours old, or the server answers HTTP 5xx, the watch treats AirNow as failed with "server error" (then the estimate, if that's on).
- **Open-Meteo** (optional, no key): `https://air-quality-api.open-meteo.com/v1/air-quality?current=us_aqi,pm2_5&timezone=GMT`

## How it works
- Screenshots of every AQI level (glance, full view and alert): [screenshots/levels-demo](screenshots/levels-demo/README.md).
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
  - **Stale: <reason>** (amber, gray number) otherwise, including when the refresh fails. The reasons are moved, old location, old data (observation more than 2 hours old), server error (the server's copy of AirNow's file is more than 2 hours old, or it answered HTTP 5xx), no phone, no location, no monitors, outside US, rate limited (HTTP 429), timeout, and HTTP nnn for any other error.
  - With no data at all, it shows a setup hint.
- **Trend arrow** (full view only, right of the number, category color): `Store.addHistory` keeps up to 8 recent readings in `h` (`[obs epoch, aqi, source, area, lat, lon]`, one per observation time and source, dropped after 4 hours). `Store.trend` compares the shown reading with the oldest matching one observed 110 to 200 minutes before it (readings come about hourly): an arrow when the AQI moved 20+ points or into another EPA category. Only the same source and place count: the same AirNow area, or Open-Meteo readings within 10 km; never AirNow against Open-Meteo. No arrow while stale. The values themselves are shown unchanged. The glance has no arrow (its first line is already trimmed for "Sensitive Groups"). Screenshots: [screenshots/trend-demo](screenshots/trend-demo/README.md). To test, temporarily force the AQI in `AqiService.mc` and seed `h` with an earlier reading in `Store.saveResult`, then revert both.
- Labels (full view, top to bottom): place, number, category, `US AQI · <pollutant>`, then
  - On screens 416 px wide and up (265 and bigger), an AirNow area with 2 or 3 pollutants (AirNow areas measure at most 3) shows `Ozone 37 · PM2.5 17 · PM10 9` there instead: each AQI as received, highest first, as many whole items as fit, never cutting a number off (the 265 and 965 fit two; a third shows only when the labels are short). From the server's ninth field, stored as `ps`. Smaller screens, single-pollutant areas and estimates keep `US AQI · <pollutant>`. Screenshots: [screenshots/pollutants](screenshots/pollutants/README.md).
  - AirNow: `40m ago · <reporting agency>` and `AirNow · preliminary` (AirNow data use guidelines);
  - Open-Meteo: `40m ago` and `Open-Meteo · estimate`. Open-Meteo has no place names, so the place is the first of these within 40 km: the phone's weather location name, then the area of the last AirNow reading; else coordinates (`40.0°N 75.2°W`). Garmin has deprecated the weather name field and the simulator returns null for it.
  - The glance's last line ends in `· prelim.` or `· estimate`.
- `Alert.mc`: the **AQI Alert**, run by the background service after each successful fetch.
  - The `alertLevel` setting (a drop-down): 0 off, 1 Unhealthy (red, 151+) or worse (the default), 2 Unhealthy for Sensitive Groups (orange, 101+) or worse.
  - It alerts when a reading reaches the chosen level and no reading in the 24 hours before it did. One alert per episode: while readings stay at that level, there is no repeat, and the next alert needs a full day without one. Orange and red are separate episodes: with the orange choice, orange air that then turns red alerts again, and a red alert also covers orange. The orange alert's icon is `alert_sensitive.png`.
  - It is a Connect IQ notification (`Notifications.showNotification`, API 5.1+): a full screen with the watch's usual vibration. The FR265 shows the title on the first screen (`AQI 162 Unhealthy`) and the body when opened (place, then `AirNow · preliminary` or `Open-Meteo · estimate`). It doesn't show the subtitle, so the title carries the number and category.
  - Garmin draws the alert's text (always white, no color option). The icon is the one part the app chooses: the launcher ring with its center in the category's EPA color (`alert_*.png`, made by `scripts/make_alert_icons.py`). Notification icons lose transparency, so the icons are opaque black where the launcher icon is see-through. They have `scope="background"` and `dithering="none"` (the compiler otherwise speckles colors outside its palette, like Hazardous maroon), which the background service needs; without it, using them crashes the background refresh, and a try/catch can't stop that.
  - Never during sleep: the alert is held while the watch is in Sleep Mode (`ActivityMonitor` `isSleepMode`, deprecated but still on the 265/265S), in Do Not Disturb, or inside the sleep window from the user's Garmin Connect profile (bedtime to wake time). A held alert goes out at the first fetch after waking, but only if that reading is still red or worse.
  - The background service writes its own state: `rt` / `st` (time of the latest red / orange-or-worse reading) and `ap` / `sp` (a red / orange alert is owed). Turning the setting off drops an owed alert. The setting counts as red unless it reads 0 or 2: right after an install or settings update it can read as null.
  - **Air is better** (`betterNotice`, off by default): after an alert went out (`bo`), a notice once a reading is below the alert level and AirNow's forecast agrees: tomorrow below the level, and before 6 p.m. local today too (a forecast is for the whole day, usually its peak, so a good morning reading on a bad-forecast day doesn't count). With no forecast for tomorrow (about a third of areas, and every Open-Meteo estimate), it waits until readings have been below the level for 3 hours (`bt` = start of that run). Held during sleep like the alert. The notice ends the episode (`rt` and `st` set to 0), so the next bad reading alerts again at once. Title `AQI 40 Air is better`, icon center in the reading's color (`alert_good.png`, `alert_moderate.png`, `alert_sensitive.png`). The forecast comes from the server's eighth field (`fc` in the stored reading). To test it, force `d["fc"]` in `AqiService.mc` as well, and remember Cloudflare may serve a cached reply for up to 5 minutes after the server changes.
  - Needs the `Notifications` and `UserProfile` permissions; the store listing will show both.
- **Complications** (`Comp` in `Shared.mc`, declared in `resources/complications/complications.xml`, `ComplicationPublisher` permission): four public complications for watch faces, the most Connect IQ allows (the compiler refuses a fifth). Ids are stable, since watch faces store them: 0 `AQI` (`93 Moderate`), 1 `AQI with color` (`🟡 93`: a circle emoji in the category's color, brown for Hazardous since there is no maroon one; Glance Ultra draws a leading emoji in Garmin's emoji font), 2 `AQI updated` (`20m ago`, the reading's age), 3 `AQI with pollutant` (`93 Ozone`, `37 PM2.5`). The background service publishes them at the end of every fetch, successful or not (a failed fetch republishes the stored reading, so the age moves on), and the glance and widget republish when they open. A complication is a fixed value, so the age only changes then. Public complications need an SVG icon (`complication.svg`). Devices without `Toybox.Complications` skip it. In the simulator, **Simulation → Complications** shows the published values.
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
The `-a` part sends the settings definition. Without it, **File → Edit Persistent Storage → Edit Application.Properties** says "No settings file found".
- **Settings → Set Position** and **Settings → Set Weather** give fake location and weather. Any North American point works: AirNow in the US, the Open-Meteo estimate in Canada and Mexico. Examples: Pittsburgh 40.5, -80.0 (AirNow); Toronto 43.65, -79.38 and Cole Harbour, NS 44.67, -63.42 (estimate: the nearest US areas are 113 km and 326 km away); Mexico City 19.43, -99.13 and Mérida 20.97, -89.62 (estimate).
- **Simulation → Background Events → Temporal Event** runs a fetch. The first one after loading the app sometimes doesn't come back; fire it again.
- **Settings → Connection Type → BLE → Not Connected** tests the "no phone" state.
- **AQI Alert:** **Settings → Sleep Mode** and **Settings → Do Not Disturb** test the sleep hold. The alert's title shows first; click the watch's START button to open it and BACK to dismiss it (Escape doesn't). To test, temporarily force a value in `AqiService.mc` and shorten `Alert.DAY` to 60 seconds, then revert both. To test each `alertLevel` choice, build with the property's default set to it. Stored state from earlier tests (`rt`, `st`) can hold back an alert for a "day"; **File → Reset All App Data** may not clear it, so wait out the 60 seconds.
- **Testing against a local server** (`npm run dev` in `server/`): point `Server.URL` in `AqiService.mc` at `http://localhost:8787/v1/cell` temporarily, and turn off **Settings → Use Device HTTPS Requirements**, or every request fails with -1001. Turn it back on, and revert the URL, afterwards.

## Side-load to the watch
1. Build for your exact model (`-d fr265` or `-d fr265s`).
2. Connect the watch with USB. On a Mac you need **Android File Transfer** or **OpenMTP**, because the watch uses MTP.
3. Copy `bin/AqiWidget.prg` to `GARMIN/APPS/` on the watch, then unplug.
4. Side-loaded apps get **no settings page** in the phone app, so they use the defaults (estimate fallback on, AQI Alert at Unhealthy (red) or worse).
5. After installing, open the glance. It says "Waiting for first update" until the first fetch comes back: about 3 to 4 minutes on a real FR265 (2026-12-14), with the phone nearby. If an app crashes on the watch, the crash is logged in `GARMIN/APPS/LOGS/CIQ_LOG.YML`.
