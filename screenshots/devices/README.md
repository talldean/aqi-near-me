# Screen sizes (simulator checks)

One watch per screen size, with a **demo value** of 128 (Unhealthy for Sensitive Groups, the widest
category text) forced in a simulator-only test build. These are not AirNow readings.

| Screen | Watch | Glance | Full view |
|---|---|---|---|
| 218 px MIP | Forerunner 255S | [glance](fr255s-glance.jpg) | [full](fr255s-full.jpg) |
| 280 px MIP | fēnix 7X | [glance](fenix7x-glance.jpg) | [full](fenix7x-full.jpg) |
| 390 px AMOLED | Forerunner 165 | [glance](fr165-glance.jpg) | [full](fr165-full.jpg) |
| 454 px AMOLED | Forerunner 965 | [glance](fr965-glance.jpg) | [full](fr965-full.jpg) |

The 360 px (265S) and 416 px (265) screens are in [../levels-demo](../levels-demo/README.md).
240 px, 260 px and 466 px fall between sizes checked here and weren't checked separately.

On the fēnix 7X the glance row is only two lines tall, so the glance drops its
"pollutant · place" line (the full view still shows both). Button-only watches
center the glance with DOWN and open the full view with START.

## Rectangular screens

Real AirNow readings for Pittsburgh (not demo values). The second pages and the
"Action Day" page 1 use a forced test forecast (an Ozone 162 Action Day today,
Moderate tomorrow), so they aren't AirNow forecasts.

| Screen | Watch | Glance | Full view | Second page |
|---|---|---|---|---|
| 320×360 AMOLED | Venu Sq 2 | [glance](venu-sq2-glance.jpg) | [regular](venu-sq2-page1.jpg), [Action Day](venu-sq2-page1-action.jpg) | [regular](venu-sq2-page2-regular.jpg), [Action Day](venu-sq2-page2-action.jpg) |
| 448×486 AMOLED | Venu X1 | | [Action Day](venu-x1-page1-action.jpg) | [Action Day](venu-x1-page2-action.jpg) |

On a rectangle the colored arc at the top is a bar. On the short Venu Sq 2 the
Action Day guidance gets two lines and ends in "…". On the Venu X1, Garmin's own
page indicator (a gray arc on the left) shows for several seconds after the app
opens, so these were taken after it faded.
