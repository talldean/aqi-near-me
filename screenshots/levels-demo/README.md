# Every AQI level (demo values)

FR265 simulator. The numbers are **demo values**, forced in a simulator-only
test build to show each category; they are not AirNow readings.

| Level | Glance | Full view | Alert | Alert, opened |
|---|---|---|---|---|
| Good (22) | [glance](1-good-glance.jpg) | [full](1-good-full.jpg) | — | — |
| Moderate (72) | [glance](2-moderate-glance.jpg) | [full](2-moderate-full.jpg) | — | — |
| Unhealthy for Sensitive Groups (128) | [glance](3-usg-glance.jpg), [265S](3-usg-glance-fr265s.jpg) | [full](3-usg-full.jpg) | [alert](3-usg-alert.jpg)* | — |
| Unhealthy (162) | [glance](4-unhealthy-glance.jpg) | [full](4-unhealthy-full.jpg) | [alert](4-unhealthy-alert.jpg) | [opened](4-unhealthy-alert-opened.jpg) |
| Very Unhealthy (250) | [glance](5-very-unhealthy-glance.jpg) | [full](5-very-unhealthy-full.jpg) | [alert](5-very-unhealthy-alert.jpg) | [opened](5-very-unhealthy-alert-opened.jpg) |
| Hazardous (350) | [glance](6-hazardous-glance.jpg) | [full](6-hazardous-full.jpg) | [alert](6-hazardous-alert.jpg) | [opened](6-hazardous-alert-opened.jpg) |

| Good (40), after an alert | — | — | [Air is better](7-better-notice.jpg)** | [opened](7-better-notice-opened.jpg)** |

The AQI Alert goes off at Unhealthy (151) and above by default. \*Only with the AQI Alert setting at "Sensitive Groups (orange) or worse". \*\*Only with the "Air is better notice" setting on (off by default).

The glance writes Unhealthy for Sensitive Groups as "Sensitive Groups", trimmed to fit: "Sensitive ..." on the 265 and "Sensitive..." on the 265S with a 3-digit number.
