import Toybox.Activity;
import Toybox.Application;
import Toybox.Background;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Weather;

// Code needed by the background service *and* the glance.

// ---------------------------------------------------------------- location
(:background, :glance)
module Loc {
    const MOVED_KM = 40.0;   // ~25 miles: beyond this, the shown reading is for somewhere else
    const STALE_LOC = 7200;  // a location older than 2 h triggers the "old location" warning

    // The freshest location we can get without starting GPS, as
    // [lat, lon, time-of-fix epoch]. Candidates, each with its own timestamp:
    //   - Activity.Info.currentLocation, only while it is a live fix (time = now)
    //   - Position.getInfo(): last GPS fix and when it was taken
    //   - Weather: the phone's location at the last weather sync, with observationTime
    //   - the copy the foreground last cached (with its source's timestamp)
    function get() as [Float, Float, Number] or Null {
        var now = Time.now().value();
        var best = null as [Float, Float, Number] or Null;

        if (Toybox has :Activity) {
            var info = Activity.getActivityInfo();
            if (info != null && info.currentLocationAccuracy != null
                    && info.currentLocationAccuracy >= Position.QUALITY_POOR) {
                best = pick(best, info.currentLocation, now);
            }
        }
        if (Toybox has :Position) {
            var pi = Position.getInfo();
            if (pi != null && pi.accuracy != Position.QUALITY_NOT_AVAILABLE && pi.when != null) {
                best = pick(best, pi.position, pi.when.value());
            }
        }
        if (Toybox has :Weather && Weather has :getCurrentConditions) {
            var wc = Weather.getCurrentConditions();
            if (wc != null && wc.observationTime != null) {
                best = pick(best, wc.observationLocationPosition, wc.observationTime.value());
            }
        }
        var c = Application.Storage.getValue("loc");
        if (c instanceof Array && c.size() >= 3 && (best == null || (c[2] as Number) > (best[2] as Number))) {
            best = [c[0].toFloat(), c[1].toFloat(), c[2] as Number];
        }
        return best;
    }

    // A place name for (lat, lon): the phone's weather location name, if that
    // location is within MOVED_KM; else null (the caller shows coordinates).
    // Used to name Open-Meteo readings, which come with no place name.
    function place(lat as Float, lon as Float) as String or Null {
        if (Toybox has :Weather && Weather has :getCurrentConditions) {
            var wc = Weather.getCurrentConditions();
            if (wc != null && wc.observationLocationName instanceof String
                    && wc.observationLocationPosition != null) {
                var d = wc.observationLocationPosition.toDegrees();
                if (km(lat, lon, d[0].toFloat(), d[1].toFloat()) < MOVED_KM) {
                    return wc.observationLocationName;
                }
            }
        }
        return null;
    }

    // Keep whichever of `best` and (p, t) is newer.
    function pick(best as [Float, Float, Number] or Null, p as Position.Location or Null, t as Number)
            as [Float, Float, Number] or Null {
        if (p == null || (best != null && (best[2] as Number) >= t)) {
            return best;
        }
        var deg = p.toDegrees();
        var lat = deg[0].toFloat();
        var lon = deg[1].toFloat();
        // (0,0) and out-of-range values mean "no fix", not the Gulf of Guinea.
        if ((lat == 0.0 && lon == 0.0) || lat > 90.0 || lat < -90.0) {
            return best;
        }
        return [lat, lon, t];
    }

    // Foreground only: remember the freshest location for the background.
    function cache() as [Float, Float, Number] or Null {
        var p = get();
        if (p != null) {
            Application.Storage.setValue("loc", p);
        }
        return p;
    }

    // Roughly inside the US (lower 48, Alaska, Hawaii, Puerto Rico and the
    // Virgin Islands)? Coarse outlines, accurate to a few tens of km at the
    // borders, which is enough: it only decides what to say when AirNow has
    // no area within 80 km. In the US that is a real gap ("no monitors");
    // in Canada and Mexico it is the normal case, and the Open-Meteo
    // estimate is the answer. Flat [lon, lat, lon, lat, ...] outlines.
    function inUS(lat as Float, lon as Float) as Boolean {
        if (lat >= 18.5 && lat <= 22.5 && lon >= -161.0 && lon <= -154.5) {
            return true;  // Hawaii
        }
        if (lat >= 17.5 && lat <= 18.7 && lon >= -68.0 && lon <= -64.3) {
            return true;  // Puerto Rico, US Virgin Islands
        }
        if (inside(lat, lon, [
                -141.0, 72.0, -141.0, 60.3, -136.5, 59.5, -133.5, 58.3, -130.0, 55.9,
                -130.6, 54.6, -180.0, 51.0, -180.0, 72.0])) {
            return true;  // Alaska
        }
        return inside(lat, lon, [
            // Pacific coast, north to south
            -124.8, 48.4, -124.6, 42.0, -124.4, 40.4, -122.5, 37.0, -120.6, 34.5, -117.1, 32.53,
            // Mexican border, then the Rio Grande
            -114.7, 32.72, -111.0, 31.33, -108.2, 31.33, -108.2, 31.78, -106.53, 31.785,
            -106.48, 31.745, -106.38, 31.70, -105.0, 30.7, -104.4, 29.6, -103.2, 28.98, -102.4, 29.8, -101.4, 29.8,
            -100.5, 28.6, -99.5, 27.5, -99.1, 26.4, -97.6, 25.93, -97.5, 25.885, -97.15, 25.95,
            // Gulf and Atlantic coasts (generous: offshore doesn't matter)
            -96.5, 25.8, -90.0, 28.5, -84.0, 29.0, -83.0, 24.4, -79.5, 24.4, -75.0, 35.3,
            -69.9, 41.2, -67.0, 44.4,
            // Canadian border, east to west: Maine, 45th parallel, St. Lawrence,
            // the Great Lakes, the 49th parallel, the Strait of Juan de Fuca
            -67.8, 47.1, -69.2, 47.45, -70.0, 46.7, -71.5, 45.0, -74.75, 45.0,
            -75.1, 44.93, -75.5, 44.705, -75.66, 44.575, -75.8, 44.52, -76.4, 44.2, -79.0, 43.3, -79.0, 42.5, -82.5, 41.7,
            -83.12, 42.05, -83.07, 42.31, -82.88, 42.36, -82.6, 42.5, -82.41, 42.95, -82.41, 43.1,
            -82.4, 45.3, -83.6, 46.1, -84.12, 46.42, -84.36, 46.505, -84.6, 46.5, -85.0, 46.8, -88.4, 48.3, -89.6, 48.0, -95.15, 49.0,
            -123.3, 49.0, -123.2, 48.3]);
    }

    // Ray casting: is (lat, lon) inside the outline?
    function inside(lat as Float, lon as Float, p as Array<Float>) as Boolean {
        var n = p.size() / 2;
        var in = false;
        var j = n - 1;
        for (var i = 0; i < n; i++) {
            var xi = p[2 * i];
            var yi = p[2 * i + 1];
            var xj = p[2 * j];
            var yj = p[2 * j + 1];
            if ((yi > lat) != (yj > lat) && lon < (xj - xi) * (lat - yi) / (yj - yi) + xi) {
                in = !in;
            }
            j = i;
        }
        return in;
    }

    // Approximate distance in km (equirectangular; fine at these distances).
    function km(lat1 as Float, lon1 as Float, lat2 as Float, lon2 as Float) as Float {
        var x = (lon2 - lon1) * Math.cos((lat1 + lat2) / 2.0 * Math.PI / 180.0) * 111.32;
        var y = (lat2 - lat1) * 110.57;
        return Math.sqrt(x * x + y * y).toFloat();
    }
}

// ---------------------------------------------------------------- schedule
(:background, :glance)
module Sched {
    const HOURLY = 3600;      // AirNow updates hourly
    const MIN_GAP = 300;      // Connect IQ temporal-event minimum (5 min)
    const STALE_FETCH = 3600; // refresh on open if last fetch is older than this

    function ensureHourly() as Void {
        if (!(Background.getTemporalEventRegisteredTime() instanceof Time.Duration)) {
            Background.registerForTemporalEvent(new Time.Duration(HOURLY));
        }
    }

    // Foreground only. Ask for a one-shot event as soon as allowed (>= 5 min
    // after the last one), and note that a refresh is pending so the UI can
    // say "Updating". The service puts the hourly schedule back when it runs.
    function refreshSoon() as Void {
        if (!pending(Application.Storage.getValue("r"))) {
            Application.Storage.setValue("pq", Time.now().value());
        }
        if (Background.getTemporalEventRegisteredTime() instanceof Time.Moment) {
            return; // one is already pending
        }
        var now = Time.now();
        var at = now;
        var last = Background.getLastTemporalEventTime();
        if (last != null) {
            var earliest = last.add(new Time.Duration(MIN_GAP));
            if (earliest.compare(now) > 0) {
                at = earliest;
            }
        }
        Background.registerForTemporalEvent(at);
    }

    // A refresh was requested after the last fetch attempt finished.
    function pending(r) as Boolean {
        var pq = Application.Storage.getValue("pq");
        if (pq == null) {
            return false;
        }
        return !(r instanceof Dictionary) || (pq as Number) > (r["t"] as Number);
    }

    // Glance / widget opened.
    function onOpen() as Void {
        var loc = Loc.cache();
        if (Background.getTemporalEventRegisteredTime() == null) {
            ensureHourly();
        }
        var now = Time.now().value();
        var r = Application.Storage.getValue("r");
        var d = Application.Storage.getValue("d");
        var refresh = !(r instanceof Dictionary) || now - (r["t"] as Number) > STALE_FETCH
                || (r["e"] != null && now - (r["t"] as Number) > MIN_GAP);

        if (loc != null && d instanceof Dictionary && d["la"] != null && d["lo"] != null) {
            // Moved ~25 mi from where the shown reading was fetched for?
            if (Loc.km(loc[0], loc[1], (d["la"] as Float), (d["lo"] as Float)) > Loc.MOVED_KM) {
                refresh = true;
            }
            // A newer location than the one the reading used: worth refetching
            // if the reading is old for location reasons.
            if (d["lt"] != null && loc[2] > (d["lt"] as Number) + 1800
                    && now - (d["lt"] as Number) > Loc.STALE_LOC) {
                refresh = true;
            }
        }
        if (refresh) {
            refreshSoon();
        }
    }
}

// ---------------------------------------------------------------- AQI helpers
(:background, :glance)
module Aqi {
    // Open-Meteo "2026-12-14T01:00" with timezone=GMT -> epoch seconds
    function isoUtcTime(s) as Number or Null {
        if (!(s instanceof String) || s.length() < 13) {
            return null;
        }
        var h = s.substring(11, 13).toNumber();
        return h == null ? null : ymdh(s, h);
    }

    // "YYYY-MM-DD..." + hour, read as UTC -> epoch seconds
    function ymdh(s as String, h as Number) as Number or Null {
        var y = s.substring(0, 4).toNumber();
        var mo = s.substring(5, 7).toNumber();
        var d = s.substring(8, 10).toNumber();
        if (y == null || mo == null || d == null) {
            return null;
        }
        return Gregorian.moment({:year => y, :month => mo, :day => d,
                                 :hour => h, :minute => 0, :second => 0}).value();
    }

    function pollutantLabel(p) as String {
        if (!(p instanceof String)) {
            return "?";
        }
        if (p.equals("OZONE") || p.equals("O3")) {
            return "Ozone";
        }
        return p;
    }

    // "40m ago", "3h ago", "2d ago"
    function ago(s as Number) as String {
        if (s < 0) { s = 0; }
        if (s < 3600) { return (s / 60) + "m ago"; }
        if (s < 172800) { return (s / 3600) + "h ago"; }
        return (s / 86400) + "d ago";
    }

    function categoryShort(a as Number) as String {
        if (a <= 50) { return "Good"; }
        if (a <= 100) { return "Moderate"; }
        if (a <= 150) { return "Sensitive Groups"; }
        if (a <= 200) { return "Unhealthy"; }
        if (a <= 300) { return "V.Unhealthy"; }
        return "Hazardous";
    }
}

// ---------------------------------------------------------------- complications
// Four complications that watch faces can show (resources/complications;
// Connect IQ allows at most four):
//   0 "AQI"                 "93 Moderate"
//   1 "AQI with color"      "🟡 93": a circle in the category's color, then the number
//   2 "AQI updated"         "20m ago": the age of the reading when it was published
//   3 "AQI with pollutant"  "93 Ozone", "37 PM2.5": the number and the main pollutant
// Keep the ids stable: watch faces store them.
//
// Published by the background service after every fetch (whether or not it
// worked, so the age moves on), and by the foreground when the glance or
// widget opens. A complication's value is a fixed string: "20m ago" is only
// redrawn when one of those happens.
(:background, :glance)
module Comp {
    const AQI = 0;
    const COLOR = 1;
    const UPDATED = 2;
    const POLLUTANT = 3;

    // d: the reading just fetched, or null to republish the stored one.
    function publish(d as Dictionary or Null) as Void {
        if (!(Toybox has :Complications)) {
            return;
        }
        if (d == null) {
            d = Application.Storage.getValue("d");
            if (!(d instanceof Dictionary)) {
                return;
            }
        }
        var aqi = d["aqi"];
        var o = d["o"];
        if (!(aqi instanceof Number) || !(o instanceof Number)) {
            return;
        }
        try {
            Complications.updateComplication(AQI, {:value => aqi + " " + Aqi.categoryShort(aqi)});
            Complications.updateComplication(COLOR, {:value => circle(aqi) + " " + aqi});
            Complications.updateComplication(UPDATED, {:value => Aqi.ago(Time.now().value() - o)});
            Complications.updateComplication(POLLUTANT, {:value => aqi + " " + pollutant(d["p"])});
        } catch (ex) {
        }
    }

    // A colored circle for the EPA category. Watch faces such as Glance Ultra
    // draw a leading emoji in Garmin's emoji font. There is no maroon circle,
    // so Hazardous gets brown.
    function circle(a as Number) as String {
        if (a <= 50) { return "🟢"; }
        if (a <= 100) { return "🟡"; }
        if (a <= 150) { return "🟠"; }
        if (a <= 200) { return "🔴"; }
        if (a <= 300) { return "🟣"; }
        return "🟤";
    }

    // "Ozone", "PM2.5", "PM10". An Open-Meteo reading's "PM2.5 9ug" loses its amount.
    function pollutant(p) as String {
        if (!(p instanceof String)) {
            return "";
        }
        var i = p.find(" ");
        return i == null ? p : p.substring(0, i);
    }
}
