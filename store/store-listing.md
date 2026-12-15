# Connect IQ store listing (draft)

Paste into the store form after uploading `AqiWidget.iq` (https://apps.garmin.com/en-US/developer/upload). Garmin shows the listing fields only after the upload is validated, so field names here may not match the form exactly.

## Title

AQI Near Me

## Description

See the air quality where you are, right on your wrist. Simple, light and free.

AQI Near Me shows the current US Air Quality Index (AQI) near you, as a glance and a full-screen view.  It also triggers alerts during waking hours for suddenly unhealthy air quality.

WHERE IT WORKS
- United States: readings from AirNow's air quality monitors.
- Canada and Mexico: an Open-Meteo estimate only, from a forecast model rather than a monitor, and labeled "estimate". This needs the "Use Open-Meteo estimate" setting, which is on by default.

HIGHLIGHTS
- Free. The air where we live isn't great, and we'd rather more people see the data than make a few hundred bucks.
- Easy on your battery. It never turns on GPS; it uses locations your watch already has, like your last activity or your phone's weather location.
- Fresh data.  It updates around once an hour, or when you've travelled far enough to be near another reporting station.  It'll show the last update time, so you can trust it.  And if it's out of date, it'll show that clearly, and try to show why.
- Alerts. It has optional notifications for bad air days, which also won't go off while you sleep.  In app settings you can turn them off, or have them start earlier, at Unhealthy for Sensitive Groups.

WHAT YOU SEE
- This shows the AQI number in the six official US EPA categories:
  - Good, Moderate, Unhealthy for Sensitive Groups, Unhealthy, Very Unhealthy, Hazardous.
- You'll see the main pollutant, the nearest reporting station, how old the reading is, and the agency that reported it.

PRIVACY
- Your location stays on your watch. To get readings, the app sends only a rough area, about 14 miles across, to the app's server, and picks the nearest station itself. No account, no API key, no tracking, no ads.
- If AirNow isn't available, the Open-Meteo estimate is requested for your location directly from Open-Meteo. Or choose "Never send my location to a third party" in the settings: the estimate then comes through the app's server too, for the same rough area, and your location never leaves your watch.

DATA AND CREDITS
- The primary data is from the US EPA AirNow (https://www.airnow.gov) and the federal, state, local and tribal air quality agencies that report to it. Each reading shows its reporting agency.  AirNow datasets are preliminary: to show fresher data, this uses their data *before* it's fully verified, they may change it later for long-term reporting.
- The fallback datasource is Open-Meteo (https://open-meteo.com), under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/), using model data from the Copernicus Atmosphere Monitoring Service (CAMS), part of the EU's Copernicus programme. These are labeled as estimates, and are not associated with AirNow.
- All of this is for information only; it's not for legal, medical, or emergency decisions.

PERMISSIONS NEEDED
- Positioning: to find air quality near you.
- Background and Communications: to refresh hourly through your phone.
- Notifications: for the AQI Alert.
- User Profile: to read your sleep schedule, so alerts never wake you.

## What's new (1.2.0)

First release: AQI glance and full view, AQI Alert, Open-Meteo estimate fallback.

## Supported devices

70 round Garmin watches with Connect IQ 5.0 or newer, including Forerunner 165/170/255/265/570/955/965/970, fēnix 7/8/9 and fēnix E, epix (Gen 2) and epix Pro, Enduro 3/4, Venu 2/3/4, vívoactive 5/6, Instinct 3 AMOLED, MARQ (Gen 2/3), Approach, Descent and D2 models. The store lists them all from the app. The AQI Alert needs Connect IQ 5.1, so Venu 2 / 2S / 2 Plus and D2 Air X10 get everything but the alert.

## Screenshots

1. `screenshots/1-good-glance.jpg`: the glance
2. `screenshots/2-good-widget.jpg`: the full view
3. `screenshots/4-updating-widget.jpg`: Updating
4. `screenshots/7-fallback-widget.jpg`: Open-Meteo estimate
5. `screenshots/9-fr265s-widget.jpg`: Forerunner 265S
6. `screenshots/levels-demo/4-unhealthy-alert.jpg`: the AQI Alert

## Store icon

`store/icon-500.png`: 500 x 500 px, sRGB. The launcher icon's design (the six official AQI colors around a green center) on a solid navy background, with no text and no Garmin branding, per Garmin's brand guidelines. Made by `scripts/make_store_icon.py`.

`store/icon-128.png`: the same design at 128 x 128 px, Garmin's optional on-device icon.

## Still to check in the form

- Category, price (free), support contact, and whether a privacy policy is required. These aren't on Garmin's public pages.
