import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Foreground-side persistence and the "what should we show" logic.
//
// Storage keys:
//   "d"   last good observation: {"aqi","p" pollutant,"a" area|null,"o" obs epoch,
//         "ps" AirNow's [[pollutant, aqi], ...] for the area|null,
//         "s" "an"|"om", "g" reporting agency|null, "f" fetch epoch,
//         "la","lo" location used, "lt" when that location fix was taken}
//   "r"   last fetch attempt:    {"t" epoch, "e" reason|null, "c" code|null, "w" warn|null}
//   "loc" [lat, lon, fix epoch]  freshest location seen by the foreground
//   "pq"  epoch a refresh was last requested; it is pending while newer than r.t
//   "pl"  [name, lat, lon] place name of the last AirNow reading, reused to
//         name Open-Meteo estimates (which have none) taken nearby
//   "dm"  [yyyymmdd, aqi]: the highest reading of the day of the newest one (alert day)
//   "h"   short reading history for the trend arrow, in the order saved:
//         [[obs epoch, aqi, source "an"|"om", area|null, lat, lon], ...]
//
// Nothing here relies on deleteValue: onBackgroundData can run in a separate
// app instance, and the simulator showed a running glance still seeing keys
// that instance had deleted. Values are compared by timestamp instead.
(:glance)
module Store {
    const STALE_OBS = 7200;   // 2 h
    const PENDING_MAX = 900;  // a requested refresh that hasn't run in 15 min isn't "Updating" any more
    // Trend arrow: compare with a reading observed 2 to 3 hours before the
    // shown one (110 to 200 min, as readings come about hourly), from the same
    // source and place. Arrow when the AQI moved TREND_PTS or more, or is in
    // a different EPA category.
    const TREND_MIN = 6600;
    const TREND_MAX = 12000;
    const TREND_PTS = 20;
    const HIST_KEEP = 14400;  // history older than 4 h before the newest reading is dropped
    const HIST_MAX = 8;
    const SAME_KM = 10.0;     // Open-Meteo readings this close count as the same place

    function saveResult(data) as Void {
        if (!(data instanceof Dictionary)) {
            return;
        }
        var t = data["t"];
        Application.Storage.setValue("r", {"t" => t, "e" => data["e"], "c" => data["c"], "w" => data["w"]});
        var d = data["d"];
        if (d instanceof Dictionary) {
            d["f"] = t;
            if (d["la"] != null && d["lo"] != null) {
                if ("an".equals(d["s"]) && d["a"] instanceof String) {
                    Application.Storage.setValue("pl", [d["a"], d["la"], d["lo"]]);
                } else if ("om".equals(d["s"]) && d["a"] == null) {
                    d["a"] = nearName(d["la"].toFloat(), d["lo"].toFloat());
                }
            }
            Application.Storage.setValue("d", d);
            addHistory(d);
            dayMax(d);
            // The background may have found a newer fix than the one the
            // foreground cached; keep "loc" the freshest, or the moved check
            // would compare against an old place and say "moved".
            var loc = Application.Storage.getValue("loc");
            if (d["la"] != null && d["lo"] != null && d["lt"] != null
                    && (!(loc instanceof Array) || (d["lt"] as Number) > (loc[2] as Number))) {
                Application.Storage.setValue("loc", [d["la"], d["lo"], d["lt"]]);
            }
        }
    }

    // What to draw. Returns null when there has never been any data
    // (caller shows setupHint()); otherwise a dictionary:
    //   :aqi :color :cat :catShort :p :area :age ("40m ago")
    //   :stale (Boolean)    show Stale: <why> and gray the number
    //   :updating (Boolean) show "Updating" instead: a refresh is on its way
    //   :why (reason text or null) :model (Boolean)
    //   :agency (reporting agency or null) :credit ("AirNow · preliminary" /
    //   "Open-Meteo · estimate") :prelim (Boolean: AirNow)
    //
    // Rule: if something is wrong but a refresh is pending and we can still
    // fetch (phone connected, and retrying could help), say "Updating" —
    // softer than "Stale". If the refresh fails or can't happen, say "Stale".
    function state() as Dictionary or Null {
        var d = Application.Storage.getValue("d");
        if (!(d instanceof Dictionary)) {
            return null;
        }
        var r = Application.Storage.getValue("r");
        var now = Time.now().value();
        var obsAge = now - (d["o"] as Number);
        var aqi = d["aqi"] as Number;

        var why = null;
        // A failure counts if it is at least as recent as the good data.
        if (r instanceof Dictionary && r["e"] != null && (r["t"] as Number) >= (d["f"] as Number)) {
            why = reasonText(r["e"], r["c"]);
        }
        if (why == null && movedFrom(d)) {
            why = "moved";
        }
        if (why == null && d["lt"] != null && now - (d["lt"] as Number) > Loc.STALE_LOC) {
            why = "old location";
        }
        if (why == null && obsAge > STALE_OBS) {
            why = "old data";
        }

        var updating = why != null && Sched.pending(r)
                && now - (Application.Storage.getValue("pq") as Number) < PENDING_MAX
                && System.getDeviceSettings().phoneConnected;
        var stale = why != null && !updating;

        var model = "om".equals(d["s"]);
        return {
            // 1 rising, -1 falling, 0 steady or unknown; none while stale
            :trend => stale ? 0 : trend(d),
            :aqi => aqi,
            :color => stale ? 0x7A7A7A : color(aqi),
            :cat => category(aqi),
            :catShort => Aqi.categoryShort(aqi),
            :p => d["p"],
            // ["Ozone 37", "PM2.5 22"]: AirNow areas measuring 2+ pollutants, else null
            :polls => model ? null : pollutantItems(d["ps"]),
            // Open-Meteo has no place names: phone weather location, else coordinates
            :area => d["a"] != null ? d["a"] : (model ? placeOf(d) : null),
            :age => Aqi.ago(obsAge),
            :stale => stale,
            :updating => updating,
            :why => why,
            :model => model,
            // AirNow data must be credited and marked preliminary (data use guidelines);
            // Open-Meteo is marked as an estimate so it's never mistaken for AirNow.
            :agency => model ? null : d["g"],
            :credit => model ? "Open-Meteo · estimate" : "AirNow · preliminary",
            :prelim => !model
        };
    }

    // Keep "dm", the day's highest reading, for the alert-day check.
    function dayMax(d as Dictionary) as Void {
        var o = d["o"];
        var a = d["aqi"];
        if (!(o instanceof Number) || !(a instanceof Number)) {
            return;
        }
        var day = ymd(new Time.Moment(o));
        var dm = Application.Storage.getValue("dm");
        if (!(dm instanceof Array) || dm.size() < 2 || day > (dm[0] as Number)
                || (day == dm[0] && a > (dm[1] as Number))) {
            Application.Storage.setValue("dm", [day, a]);
        }
    }

    function ymd(m as Time.Moment) as Number {
        var i = Gregorian.info(m, Time.FORMAT_SHORT);
        return (i.year as Number) * 10000 + (i.month as Number) * 100 + (i.day as Number);
    }

    // Is today an alert day, and what do we know about today and tomorrow?
    // An alert day has any of: a reading today at or above the AQI Alert
    // level, AirNow's forecast for today at or above it, or an AirNow Action
    // Day. The level is the alertLevel setting's (orange, else red, also
    // when alerts are off). Categories are 1 Good to 6 Hazardous, 0 unknown.
    // Returns null with no data, else:
    //   :alert (Boolean) :why [Strings: "reading" "forecast" "action"]
    //   :color pill color: the worst category today, at least the level's
    //   :worst today's worst category, from readings and the forecast
    //   :thr the level's category
    //   :today / :tomorrow AirNow forecast [yyyymmdd, cat, pollutant, aqi|null, actionDay] or null
    //   :readCat today's worst reading's category
    function today() as Dictionary or Null {
        var d = Application.Storage.getValue("d");
        if (!(d instanceof Dictionary)) {
            return null;
        }
        var thr = Application.Properties.getValue("alertLevel") == 2 ? 3 : 4;
        var now = Time.now();
        var t = ymd(now);
        var tm = ymd(now.add(new Time.Duration(86400)));
        var ft = null;
        var fm = null;
        var fc = d["fc"];
        if (fc instanceof Array) {
            for (var i = 0; i < fc.size(); i++) {
                var e = fc[i];
                if (e instanceof Array && e.size() >= 2 && e[0] instanceof Number && e[1] instanceof Number) {
                    if (e[0] == t) {
                        ft = e;
                    } else if (e[0] == tm) {
                        fm = e;
                    }
                }
            }
        }
        var rc = 0;
        var dm = Application.Storage.getValue("dm");
        if (dm instanceof Array && dm.size() >= 2 && dm[0] == t && dm[1] instanceof Number) {
            rc = level(dm[1] as Number) + 1;
        }
        var fcat = ft != null ? ft[1] as Number : 0;
        var why = [] as Array<String>;
        if (rc >= thr) {
            why.add("reading");
        }
        if (fcat >= thr) {
            why.add("forecast");
        }
        if (ft != null && ft.size() >= 5 && ft[4] == 1) {
            why.add("action");
        }
        var worst = rc > fcat ? rc : fcat;
        return {
            :alert => why.size() > 0,
            :why => why,
            :color => catColor(worst > thr ? worst : thr),
            :worst => worst,
            :thr => thr,
            :today => ft,
            :tomorrow => fm,
            :readCat => rc
        };
    }

    // EPA color and name of a category, 1 Good to 6 Hazardous
    function catColor(c as Number) as Number {
        return color([25, 25, 75, 125, 175, 250, 400][c < 0 ? 0 : (c > 6 ? 6 : c)]);
    }

    function catName(c as Number) as String {
        return category([25, 25, 75, 125, 175, 250, 400][c < 0 ? 0 : (c > 6 ? 6 : c)]);
    }

    // Text color on a pill: white on the dark purple and maroon, else black
    function ink(bg as Number) as Number {
        return bg == 0x8F3F97 || bg == 0x7E0023 ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
    }

    // Add the reading to "h". One entry per observation time and source:
    // fetching the same observation again replaces it.
    function addHistory(d as Dictionary) as Void {
        if (!(d["o"] instanceof Number) || !(d["aqi"] instanceof Number)) {
            return;
        }
        var o = d["o"] as Number;
        var old = Application.Storage.getValue("h");
        var h = [] as Array;
        if (old instanceof Array) {
            for (var i = 0; i < old.size(); i++) {
                var e = old[i];
                if (e instanceof Array && e.size() >= 6 && e[0] instanceof Number
                        && !((e[0] as Number) == o && d["s"].equals(e[2]))
                        && o - (e[0] as Number) <= HIST_KEEP) {
                    h.add(e);
                }
            }
        }
        h.add([o, d["aqi"], d["s"], d["a"], d["la"], d["lo"]]);
        while (h.size() > HIST_MAX) {
            h = h.slice(1, null);
        }
        Application.Storage.setValue("h", h);
    }

    // 1 when the AQI rose substantially over the last 2 to 3 hours, -1 when it
    // fell, 0 when steady or there is no earlier reading to compare with.
    // Only compares readings from the same source and place: an AirNow area
    // with the same area, an Open-Meteo estimate with one within SAME_KM.
    function trend(d as Dictionary) as Number {
        var h = Application.Storage.getValue("h");
        if (!(h instanceof Array) || !(d["o"] instanceof Number)) {
            return 0;
        }
        var o = d["o"] as Number;
        var aqi = d["aqi"] as Number;
        var an = "an".equals(d["s"]);
        var prev = null;
        var best = 0;
        for (var i = 0; i < h.size(); i++) {   // the matching reading farthest back wins
            var e = h[i];
            if (!(e instanceof Array) || e.size() < 6 || !(e[0] instanceof Number) || !(e[1] instanceof Number)) {
                continue;
            }
            var dt = o - (e[0] as Number);
            if (dt < TREND_MIN || dt > TREND_MAX || dt <= best || !(d["s"].equals(e[2]))) {
                continue;
            }
            if (an) {
                if (!(e[3] instanceof String) || !(e[3] as String).equals(d["a"])) {
                    continue;
                }
            } else if (e[4] == null || e[5] == null || d["la"] == null || d["lo"] == null
                    || Loc.km(e[4].toFloat(), e[5].toFloat(), d["la"].toFloat(), d["lo"].toFloat()) > SAME_KM) {
                continue;
            }
            prev = e[1] as Number;
            best = dt;
        }
        if (prev == null) {
            return 0;
        }
        var delta = aqi - prev;
        if (delta >= TREND_PTS || (delta > 0 && level(aqi) != level(prev))) {
            return 1;
        }
        if (-delta >= TREND_PTS || (delta < 0 && level(aqi) != level(prev))) {
            return -1;
        }
        return 0;
    }

    // EPA category, 0 (Good) to 5 (Hazardous)
    function level(a as Number) as Number {
        if (a <= 50) { return 0; }
        if (a <= 100) { return 1; }
        if (a <= 150) { return 2; }
        if (a <= 200) { return 3; }
        if (a <= 300) { return 4; }
        return 5;
    }

    // ["Ozone 37", "PM2.5 22", "PM10 15"], highest first, each AQI as
    // received; null unless there are at least two.
    function pollutantItems(ps) as Array<String> or Null {
        if (!(ps instanceof Array) || ps.size() < 2) {
            return null;
        }
        var out = [] as Array<String>;
        for (var i = 0; i < ps.size(); i++) {
            var e = ps[i];
            if (!(e instanceof Array) || e.size() < 2 || !(e[1] instanceof Number)) {
                return null;
            }
            out.add(Aqi.pollutantLabel(e[0]) + " " + e[1]);
        }
        return out;
    }

    // Name for an Open-Meteo reading saved without one: a nearby place name,
    // else "39.3°N 116.2°W".
    function placeOf(d as Dictionary) as String or Null {
        if (d["la"] == null || d["lo"] == null) {
            return null;
        }
        var n = nearName(d["la"].toFloat(), d["lo"].toFloat());
        return n != null ? n : coords(d["la"], d["lo"]);
    }

    // A place name within ~25 mi of (lat, lon): the phone's weather location
    // name, else the last AirNow reporting area; null if neither is near.
    function nearName(lat as Float, lon as Float) as String or Null {
        var n = Loc.place(lat, lon);
        if (n != null) {
            return n;
        }
        var pl = Application.Storage.getValue("pl");
        if (pl instanceof Array && pl.size() >= 3
                && Loc.km(lat, lon, pl[1].toFloat(), pl[2].toFloat()) < Loc.MOVED_KM) {
            return pl[0] as String;
        }
        return null;
    }

    // "39.3°N 116.2°W"
    function coords(la, lo) as String or Null {
        if (la == null || lo == null) {
            return null;
        }
        var a = la.toFloat();
        var o = lo.toFloat();
        return (a < 0 ? -a : a).format("%.1f") + "°" + (a < 0 ? "S " : "N ")
                + (o < 0 ? -o : o).format("%.1f") + "°" + (o < 0 ? "W" : "E");
    }

    // No data ever: tell the user what to do instead of showing a zero.
    // True when the freshest known location is ~25 mi or more from where the
    // shown reading was fetched for.
    function movedFrom(d as Dictionary) as Boolean {
        var loc = Application.Storage.getValue("loc");
        if (!(loc instanceof Array) || d["la"] == null || d["lo"] == null) {
            return false;
        }
        return Loc.km(loc[0] as Float, loc[1] as Float, d["la"] as Float, d["lo"] as Float) > Loc.MOVED_KM;
    }

    function setupHint() as String {
        var r = Application.Storage.getValue("r");
        if (r instanceof Dictionary && r["e"] != null) {
            return "No data yet:\n" + reasonText(r["e"], r["c"]);
        }
        return "Waiting for\nfirst update";
    }

    function reasonText(e, c) as String {
        if ("nophone".equals(e)) { return "no phone"; }
        if ("noloc".equals(e)) { return "no location"; }
        if ("nodata".equals(e)) { return "no monitors"; }
        if ("outside".equals(e)) { return "outside US"; }
        if ("noest".equals(e)) { return "no estimate"; }
        if ("server".equals(e)) { return "server error"; }
        if ("http".equals(e)) {
            if (c == 429) { return "rate limited"; }
            if (c instanceof Number && c >= 500) { return "server error"; }
            if (c == -300) { return "timeout"; }
            return "HTTP " + c;
        }
        return e.toString();
    }

    // EPA AQI breakpoints and official colors (required by AirNow data use guidelines)
    function color(a as Number) as Number {
        if (a <= 50) { return 0x00E400; }
        if (a <= 100) { return 0xFFFF00; }
        if (a <= 150) { return 0xFF7E00; }
        if (a <= 200) { return 0xFF0000; }
        if (a <= 300) { return 0x8F3F97; }
        return 0x7E0023;
        // Official EPA RGB values (AQI Technical Assistance Document). AirNow's
        // data use guidelines require them, so don't brighten these for AMOLED.
    }

    function category(a as Number) as String {
        if (a <= 50) { return "Good"; }
        if (a <= 100) { return "Moderate"; }
        if (a <= 150) { return "Unhealthy (Sens.)"; }
        if (a <= 200) { return "Unhealthy"; }
        if (a <= 300) { return "V.Unhealthy"; }
        return "Hazardous";
    }

    // Trim text with "..." until it fits in maxW pixels.
    function fit(dc as Graphics.Dc, t as String, f as Graphics.FontType, maxW as Number) as String {
        if (dc.getTextWidthInPixels(t, f) <= maxW) {
            return t;
        }
        var n = t.length();
        while (n > 1) {
            n--;
            var c = t.substring(0, n) + "...";
            if (dc.getTextWidthInPixels(c, f) <= maxW) {
                return c;
            }
        }
        return t.substring(0, 1);
    }
}
