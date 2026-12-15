# AQI Near Me

Shows the current US Air Quality Index (AQI) near you on your Garmin watch, as a glance and a full-screen view. It's free, it never turns on GPS, and it can alert you when the air turns unhealthy.

**Get it:** [AQI Near Me on the Connect IQ store](https://apps.garmin.com/apps/af3677c9-6409-4fc8-a6a9-c6abf913b150), free. Install it from the Connect IQ app on your phone.

**Where it works:** the US gets AirNow readings from air quality monitors. Canada and Mexico get an Open-Meteo estimate only (a forecast model, not a monitor), with the **Use Open-Meteo estimate** setting on, as it is by default.

| Glance | Full view |
|---|---|
| ![Glance](screenshots/levels-demo/1-good-glance.jpg) | ![Full view](screenshots/levels-demo/1-good-full.jpg) |

*Forerunner 265 simulator, with a demo value. Every AQI level: [screenshots/levels-demo](screenshots/levels-demo/README.md).*

## Get it
- **Garmin Connect IQ store:** submitted, and in Garmin's review.
- **Supported watches:** 73 Garmin watches with Connect IQ 5.0 or newer, including Forerunner 165/170/255/265/570/955/965/970, fēnix 7/8/9 and fēnix E, epix (Gen 2) and epix Pro, Enduro 3/4, Venu 2/3/4, Venu Sq 2 and Venu X1, vívoactive 5/6, Instinct 3 AMOLED, MARQ (Gen 2/3), Approach, Descent and D2 models. Venu 2 / 2S / 2 Plus, Venu Sq 2 and D2 Air X10 get everything but the AQI Alert, which needs Connect IQ 5.1.

## What you see
- **The AQI number,** colored in the six official US EPA categories: Good, Moderate, Unhealthy for Sensitive Groups, Unhealthy, Very Unhealthy and Hazardous. The glance shortens "Unhealthy for Sensitive Groups" to "Sensitive Groups".
- **Where and what:** the nearest reporting area, and the pollutant with the highest AQI there (such as ozone or PM2.5). On larger screens (Forerunner 265 and bigger), where an area measures more than one pollutant, the full view lists them with their own AQI numbers, highest first, as many as fit on one line, for example "Ozone 42 · PM2.5 19". The big number is always the highest of them.
- **How old it is:** for example "40m ago". AirNow readings are marked "preliminary"; Open-Meteo readings are marked "estimate".
- **Who reported it:** the full view names the air quality agency behind each AirNow reading.
- **Which way it's heading:** the full view shows a small arrow next to the number when the AQI has risen or fallen a lot in the last 2 to 3 hours (20 points or more, or into another category). No arrow means it's steady, or there isn't an earlier reading to compare yet. ([Demo screenshots](screenshots/trend-demo/README.md).)
- **Action Days:** when the local air agency calls an Air Quality Action Day in AirNow's forecast, the glance shows an **Action Day** pill and the full view an **Action Day ▼** pill.
- **Today and tomorrow:** press DOWN (or swipe up) in the full view for a second page: today's worst category, AirNow's forecast pollutant and AQI, today's highest reading so far, Action Days, whether an AQI Alert went out, tomorrow's forecast, and the EPA's health advice for today. The dots on the right edge show there's a second page. ([Screenshots](screenshots/action-day/README.md).)

## Updates
- The app refreshes about once an hour. When you open it after moving more than about 25 miles, it refreshes right away.
- It never turns on GPS. It uses locations your watch already has: your last activity, its last known position, or your phone's weather location.
- Readings come through your phone, so the phone needs to be nearby with Garmin Connect running.

When a reading can't be refreshed, you'll see why:
- **Updating** (blue): a refresh is on its way.
- **Stale: _reason_** (amber, with the number in gray): the reading shown is out of date. Common reasons:
  - **no phone:** the watch isn't connected to your phone.
  - **no location:** the watch has no recent location. Recording an outdoor activity gives it one.
  - **moved / old location:** you've moved, or the location is old; it will refresh.
  - **old data:** the latest reading is more than 2 hours old.
  - **no monitors:** in the US, there's no AirNow reporting area within 80 km (50 miles), and the estimate is off or failed.
  - **outside US:** in Canada or Mexico with the estimate turned off. AirNow covers the US only; turn on **Use Open-Meteo estimate**.
  - **no estimate:** outside the US, Open-Meteo returned 0 (a gap in its model, not clean air), even from its worldwide model. It tries again at the next hourly update.
  - **server error / timeout / HTTP _nnn_:** the data couldn't be fetched. It will try again.

## Settings
In the Connect IQ app (or Garmin Connect) on your phone:
- **Use Open-Meteo estimate** (on by default): when AirNow can't be used, show an Open-Meteo estimate instead. In Canada and Mexico this is the only source.
- **Open-Meteo estimate** (a choice), how the estimate is fetched:
  - **Fresher data (sends your location to Open-Meteo)**, the default: the watch asks Open-Meteo for its own location, through your phone.
  - **Never send my location to a third party:** the watch asks only this app's server, for its rough area (about 14 miles across), as it does for AirNow. The server asks Open-Meteo for the middle of that area and keeps the forecast for up to 6 hours, so the estimate is for a point up to about 10 miles away and can be a few hours older. Open-Meteo never sees your location or your phone's address.
- **AQI Alert**: a full-screen alert when the air turns bad. Choose **Off**, **Unhealthy (red) or worse** (151+, the default), or **Sensitive Groups (orange) or worse** (101+), for people with asthma, heart or lung conditions, children and older adults. One alert per bad-air episode (with the orange choice, orange air that then turns red alerts again), and never while you sleep: it waits for your Garmin sleep schedule, Sleep Mode and Do Not Disturb.
- **Forecast alert: warn the day before** (on by default): an alert the day before when AirNow's forecast says tomorrow will reach your AQI Alert level and today didn't, such as "Tomorrow: Unhealthy 162". At most one alert a day, and never while you sleep. If you were warned, there's no second alert when that day comes, unless the air turns worse than the forecast said. Off when the AQI Alert is off.
- **Air is better notice, after an AQI Alert** (off by default): a notice once the air is below your alert level again and AirNow's forecast says it should stay that way, so a short dip doesn't count. Where there's no forecast, it waits for 3 hours of better readings. Like the alert, it vibrates and waits until you're awake.

## On your watch face
AQI Near Me publishes four **complications** that watch faces can show (on watches with Connect IQ complications, such as the Forerunner 265):
- **AQI**: `93 Moderate`
- **AQI with color**: `🟡 93`, a circle in the category's color and the number
- **AQI with pollutant**: `93 Ozone`, the number and the main pollutant
- **AQI updated**: how old the reading is, `20m ago`. It's written when the app fetches a reading (about hourly) or when you open it, and doesn't count up in between.

To use one with a watch face that takes Connect IQ complications (such as Glance Ultra): in the watch face's customize menu, choose a field and pick the AQI Near Me complication.

## Privacy
To get readings from AirNow, the app sends only a rough area, about 14 miles across, to the app's server, and picks the nearest reporting area from there. If the Open-Meteo estimate is used, by default your location is sent to Open-Meteo to fetch it, but no other data is added to the request. With **Open-Meteo estimate** set to **Never send my location to a third party**, the estimate comes through the app's server too, for the same rough area, and your location never leaves the watch.  

The app keeps only a little data, in its own storage on the watch: the latest reading, your last location and place name, up to 8 recent readings (for the trend arrow), today's highest reading, and when alerts went out. Each is overwritten as new data comes in, so it never grows, and none of it is sent anywhere else. Uninstalling the app deletes it. The app keeps no logs.

## Data and credits
- **Air quality data:** U.S. EPA [AirNow](https://www.airnow.gov) and the federal, state, local and tribal agencies that report to it. AirNow data is preliminary: it's shown before it's fully verified, and may change later.
- **Fallback:** air quality estimates from [Open-Meteo.com](https://open-meteo.com/), from a forecast model, not a monitor, under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The model data is from the [Copernicus Atmosphere Monitoring Service](https://atmosphere.copernicus.eu/) (CAMS), part of the EU's Copernicus programme.
- The data rules the app follows: [AirNow](airnow-data-use-guidelines.md), [Open-Meteo](open-meteo-data-use-guidelines.md).
- For information only; not for legal, medical or emergency decisions.

## Developers
Build, simulator and side-load steps, and how the app works inside: [DEVELOPMENT.md](DEVELOPMENT.md). The data server: [server/](server/README.md).
