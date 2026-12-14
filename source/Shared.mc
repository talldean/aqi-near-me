import Toybox.Activity;
import Toybox.Application;
import Toybox.Background;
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
    // AirNow labels -> UTC offset in hours. localTimeZone follows DST ("PDT").
    function tzOffset(tz) as Number or Null {
        if (!(tz instanceof String)) {
            return null;
        }
        var t = tz.toUpper();
        var names = ["UTC", "GMT", "HST", "AKST", "AKDT", "PST", "PDT", "MST", "MDT",
                     "CST", "CDT", "EST", "EDT", "AST", "ADT", "SST", "CHST"];
        var offs  = [0, 0, -10, -9, -8, -8, -7, -7, -6, -6, -5, -5, -4, -4, -3, -11, 10];
        for (var i = 0; i < names.size(); i++) {
            if (t.equals(names[i])) {
                return offs[i];
            }
        }
        return null;
    }

    // dateObserved "2026-10-24", hourObserved "19:00" (start of NowCast hour),
    // localTimeZone "PDT"  ->  epoch seconds (UTC)
    function airNowObsTime(date, hour, tz) as Number or Null {
        if (!(date instanceof String) || date.length() < 10) {
            return null;
        }
        var h = hour;
        if (h instanceof String) {
            h = h.substring(0, h.find(":") != null ? h.find(":") : h.length()).toNumber();
        }
        if (!(h instanceof Number)) {
            return null;
        }
        var m = ymdh(date, h);
        if (m == null) {
            return null;
        }
        var off = tzOffset(tz);
        // Unknown label: the reporting area is near us, so use the watch's zone.
        var offSec = off != null ? off * 3600 : System.getClockTime().timeZoneOffset;
        return m - offSec;
    }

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
}
