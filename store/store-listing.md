# Connect IQ store listing

Our copy of the store listing. The store page is the authority: edit it there ("Edit Details" on the app's page), then copy the result back here.

## Title

AQI Near Me

## Description

As live on the store (https://apps.garmin.com/apps/af3677c9-6409-4fc8-a6a9-c6abf913b150), read from the store page on 2026-12-15 after the 1.4.2 upload. The store shows a blank line between list items; they're single lines here. The "## Supported devices" line is part of the live text: the store shows it as typed.

```text
See the air quality where you are, right on your wrist. Simple, light and free.

AQI Near Me shows the current US Air Quality Index (AQI) near you, as a glance and a full-screen view. It also triggers alerts during waking hours for suddenly unhealthy air quality.

HIGHLIGHTS
- Free. The air where we live isn't great, and we'd rather more people see the data than make a few hundred bucks.
- Easy on your battery. It never turns on GPS; it uses locations your watch already has, like your last activity or your phone's weather location.
- Fresh data. It updates around once an hour, or when you've travelled far enough to be near another reporting station. It'll show the last update time, so you can trust it. And if it's out of date, it'll show that clearly, and try to show why.
- Alerts. It has optional notifications for bad air days, which also won't go off while you sleep. You can turn it off in app settings.
- Complications. It exports the AQI score to several watch complications, so that custom watch faces can show AQI data.

WHAT YOU SEE
- This shows the AQI score in the six official US EPA categories:
- Good, Moderate, Unhealthy for Sensitive Groups, Unhealthy, Very Unhealthy, Hazardous.
- You'll see the main pollutant, the nearest reporting station, how old that reading is, and the source that reported it.

HEALTH GUIDANCE
What does each AQI level mean? Full explanation here: https://www.airnow.gov/aqi/aqi-basics/

DATA AND CREDITS
- This app is for information only; it's not for legal, medical, or emergency decisions.
- Primary air quality data comes from the U.S. EPA AirNow, which uses the federal, state, local and tribal agencies that report to it. AirNow data is preliminary: to have fresher data, it's shown before it's fully verified.
- Fallbacks: air quality estimates from Open-Meteo.com, from a forecast model, not a monitor, under CC BY 4.0. The model data is from the Copernicus Atmosphere Monitoring Service (CAMS) , part of the EU's -Copernicus programme.
- Links:
- AirNow: https://www.airnow.gov/
- Open-Meteo: https://open-meteo.com/
- CAMS: https://atmosphere.copernicus.eu/
- CAMS CC BY 4.0 License: https://creativecommons.org/licenses/by/4.0/

PRIVACY
- The app stores your last location, until it updates again, so it can tell if you moved a substantial distance (25+ miles).
- The app runs a cache server on Cloudflare. This server stores data from AirNow and OpenMeteo, so we can query their servers less often, and keep the app free. (I pay for the Cloudflare server.)
- For AirNow data, the primary source, that cache server is always used. The cache server updates every 15 minutes, so data is very fresh. No user data is sent to AirNow.
- For Open-Meteo data, Open-Meteo only allows updating the cache server twice a day; this isn't very often. So by default, the app does send location data directly to Open-Meteo. If you want to not do that, there's an option in the settings to fall back to the twice-a-day data on the cache server for Open-Meteo.

PERMISSIONS NEEDED
- Positioning: to find air quality near you.
- Background and Communications: to refresh hourly through your phone.
- Notifications: for the AQI Alert.
- User Profile: to read your sleep schedule, so alerts never wake you.
- Complications: to optionally show the AQI on your watch face.

## Supported devices

73 Garmin watches with Connect IQ 5.0 or newer, including Forerunner 165/170/255/265/570/955/965/970, fēnix 7/8/9 and fēnix E, epix (Gen 2) and epix Pro, Enduro 3/4, Venu 2/3/4/Sq 2/X1, vívoactive 5/6, Instinct 3 AMOLED, MARQ (Gen 2/3), Approach, Descent and D2 models. The store lists them all from the app. The AQI Alert needs Connect IQ 5.1, so Venu 2 / 2S / 2 Plus / SQ 2 and D2 Air X10 don't get alerts.
```

## Store page facts (2026-12-15)

- Live: v1.4.2, latest release December 15, 2026 (first release December 14), 55 KB, widget, free.
- Permissions shown: Communication & Data Transmission, Background Activity, Location & Tracking, On-Device Alerts & Notifications, User Profile.

## What's new

As live on the store for v1.4.2 (it keeps the v1.3 notes below):

```text
v1.4.2 adds:
- Bugfix; an API choice was silencing alerts if the app wasn't open. Fixed.
- Action Day: removed. In addition to official Alert Days, this was confusing.
- UI Updates for the alerts and details page; use more of the EPA's colors to make this faster to read.
- New watches: Venu Sq 2, Venu Sq 2 Music and Venu X1.

v1.3 adds:
- Air Action Days, so you can see if there's a significant announced event near you.
- Complications, so you can optionally display AQI data to a custom watch face.
- Initial Internationalization, adding Mexico and Canada.
- Open-Meteo Cache Option, in settings you can choose fresher data (default) vs fewer requests.

Tried to make this work without a phone whenever possible, but in most cases, Garmin watches don't have the needed hardware.
```

## What's new (1.2.0)

First release: AQI glance and full view, AQI Alert, Open-Meteo estimate fallback.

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
