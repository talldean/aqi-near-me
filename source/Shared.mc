import Toybox.Activity;
import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Weather;

// Code needed by the background service *and* the glance.

// ---------------------------------------------------------------- location
(:background, :glance)
module Loc {
    // Priority: 1) activity location  2) phone weather location  3) cached.
    // None of these starts a GPS fix.
    function fromSensors() as [Float, Float] or Null {
        var p = null;
        if (Toybox has :Activity) {
            var info = Activity.getActivityInfo();
            if (info != null) {
                p = info.currentLocation;
            }
        }
        if (p == null && Toybox has :Weather && Weather has :getCurrentConditions) {
            var wc = Weather.getCurrentConditions();
            if (wc != null) {
                p = wc.observationLocationPosition;
            }
        }
        if (p == null) {
            return null;
        }
        var deg = p.toDegrees();
        var lat = deg[0].toFloat();
        var lon = deg[1].toFloat();
        // (0,0) and out-of-range values mean "no fix", not the Gulf of Guinea.
        if ((lat == 0.0 && lon == 0.0) || lat > 90.0 || lat < -90.0) {
            return null;
        }
        return [lat, lon];
    }

    function get() as [Float, Float] or Null {
        var p = fromSensors();
        if (p != null) {
            return p;
        }
        var c = Application.Storage.getValue("loc");
        if (c instanceof Array && c.size() >= 2) {
            return [c[0].toFloat(), c[1].toFloat()];
        }
        return null;
    }

    // Foreground only: remember where we last were, for the background.
    function cache() as Void {
        var p = fromSensors();
        if (p != null) {
            Application.Storage.setValue("loc", [p[0], p[1], Time.now().value()]);
        }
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

    // Ask for a one-shot event as soon as allowed (>= 5 min after the last
    // one). The service puts the hourly schedule back when it runs.
    function refreshSoon() as Void {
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

    // Glance / widget opened.
    function onOpen() as Void {
        Loc.cache();
        if (Background.getTemporalEventRegisteredTime() == null) {
            ensureHourly();
        }
        var r = Application.Storage.getValue("r");
        var now = Time.now().value();
        if (!(r instanceof Dictionary) || now - (r["t"] as Number) > STALE_FETCH
                || (r["e"] != null && now - (r["t"] as Number) > MIN_GAP)) {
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
