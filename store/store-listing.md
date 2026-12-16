# Connect IQ store listing

Our copy of the store listing. The store page is the authority: edit it there ("Edit Details" on the app's page), then copy the result back here.

## Title

AQI Near Me

## Description

As live on the store (https://apps.garmin.com/apps/af3677c9-6409-4fc8-a6a9-c6abf913b150), read from the store page on 2026-12-15. The store shows a blank line between list items; they're single lines here. The last paragraph, under "## Supported devices", is part of the live description.

```text
See the air quality where you are, right on your wrist. Simple, light and free.

AQI Near Me shows the current US Air Quality Index (AQI) near you, as a glance and a full-screen view. It also triggers alerts during waking hours for suddenly unhealthy air quality.

HIGHLIGHTS
- Free. The air where we live isn't great, and we'd rather more people see the data than make a few hundred bucks.
- Easy on your battery. It never turns on GPS; it uses locations your watch already has, like your last activity or your phone's weather location.
- Fresh data. It updates around once an hour, or when you've travelled far enough to be near another reporting station. It'll show the last update time, so you can trust it. And if it's out of date, it'll show that clearly, and try to show why.
- Alerts. It has optional notifications for bad air days, which also won't go off while you sleep. You can turn it off in app settings.

WHAT YOU SEE
- This shows the AQI number in the six official US EPA categories:
- Good, Moderate, Unhealthy for Sensitive Groups, Unhealthy, Very Unhealthy, Hazardous.
- You'll see the main pollutant, the nearest reporting station, how old the reading is, and the agency that reported it.

HEALTH GUIDANCE
What each AQI level means, from the US EPA's definitions:
- Good (0-50, green): Air quality is satisfactory, and air pollution poses little or no risk.
- Moderate (50-100, yellow): Air quality is acceptable. However, there may be a risk for some people, particularly those who are unusually sensitive to air pollution.
- Unhealthy for Sensitive Groups (100-150, orange): Members of sensitive groups may experience health effects. The general public is less likely to be affected.
- Unhealthy (150-200, red): Some members of the general public may experience health effects; members of sensitive groups may experience more serious health effects.
- Very Unhealthy (200-300, purple): Health alert: The risk of health effects is increased for everyone.
- Hazardous (300 and higher, maroon): Health warning of emergency conditions: everyone is more likely to be affected.

DATA AND CREDITS
- This app is for information only; it's not for legal, medical, or emergency decisions.
- Air quality data: U.S. EPA AirNow and the federal, state, local and tribal agencies that report to it. AirNow data is preliminary: it's shown before it's fully verified, and may change later.
- Fallbacks: air quality estimates from Open-Meteo.com, from a forecast model, not a monitor, under CC BY 4.0. The model data is from the Copernicus Atmosphere Monitoring Service (CAMS) , part of the EU's -Copernicus programme.
- Links:
- AirNow: https://www.airnow.gov/
- Open-Meteo: https://open-meteo.com/
- CAMS: https://atmosphere.copernicus.eu/
- CAMS CC BY 4.0 License: https://creativecommons.org/licenses/by/4.0/

PRIVACY
- Your location stays on your watch. To get readings, the app sends only a rough area, about 14 miles across, to the app's server, and picks the nearest station itself. No account, no API key, no tracking, no ads.
- If AirNow isn't available, an estimate is requested for your location from Open-Meteo; when using the fallback, this sends location data directly to Open-Meteo.

PERMISSIONS NEEDED
- Positioning: to find air quality near you.
- Background and Communications: to refresh hourly through your phone.
- Notifications: for the AQI Alert.
- User Profile: to read your sleep schedule, so alerts never wake you.

## Supported devices

70 round Garmin watches with Connect IQ 5.0 or newer, including Forerunner 165/170/255/265/570/955/965/970, fēnix 7/8/9 and fēnix E, epix (Gen 2) and epix Pro, Enduro 3/4, Venu 2/3/4, vívoactive 5/6, Instinct 3 AMOLED, MARQ (Gen 2/3), Approach, Descent and D2 models. The store lists them all from the app. The AQI Alert needs Connect IQ 5.1, so Venu 2 / 2S / 2 Plus and D2 Air X10 get everything but the alert.
```

## Store page facts (2026-12-15)

- Live: v1.2.0 (Internal: 1), released December 14, 2026, 33 KB, widget, free.
- Permissions shown: Communication & Data Transmission, Background Activity, Location & Tracking, On-Device Alerts & Notifications, User Profile.

## What's new (1.4.1)

Draft for the upload form:

```text
- Fix: AQI Alerts now show on watches that dropped them (found on the Forerunner 265). If you had alerts on and never saw one, this is why.
- Alerts show the category's EPA color, and have a Details choice that opens the second page.
- Action Day: the pill and the second page now use AirNow's own term (it replaces "Alert day").
- Second page reordered: today's worst, the forecast, tomorrow, then the Action Day pill and the EPA's advice.
- New watches: Venu Sq 2, Venu Sq 2 Music and Venu X1.
```

Supported devices paragraph for the description, for this upload (replaces the one above):

```text
73 Garmin watches with Connect IQ 5.0 or newer, including Forerunner 165/170/255/265/570/955/965/970, fēnix 7/8/9 and fēnix E, epix (Gen 2) and epix Pro, Enduro 3/4, Venu 2/3/4, Venu Sq 2 and Venu X1, vívoactive 5/6, Instinct 3 AMOLED, MARQ (Gen 2/3), Approach, Descent and D2 models. The store lists them all from the app. The AQI Alert needs Connect IQ 5.1, so Venu 2 / 2S / 2 Plus, Venu Sq 2 and D2 Air X10 get everything but the alert.
```

## What's new (1.3.0)

Draft for the upload form:

```text
- Alert day: a pill on the glance and the full view when today's air reaches your AQI Alert level, and a second page (press DOWN or swipe up) with today, tomorrow's forecast and the EPA's advice for outdoor activity.
- Forecast alert: a warning the day before when AirNow's forecast says tomorrow will reach your alert level. On by default; turn it off in settings.
- Choose the AQI Alert level: Unhealthy (red), Unhealthy for Sensitive Groups (orange), or off.
- "Air is better" notice after an alert, when the air and the forecast say it's over (off by default).
- Trend arrow when the AQI rose or fell a lot in the last few hours.
- Every pollutant's AQI in the full view, on larger screens.
- Watch-face complications: AQI, AQI with color, AQI with pollutant, and AQI updated.
- Canada and Mexico: the Open-Meteo estimate without a "no monitors" warning.
- New setting: get the Open-Meteo estimate without sending your location to a third party.
- Fix: a gap in Open-Meteo's European model no longer shows as "0 Good".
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
