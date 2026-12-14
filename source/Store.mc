import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// Foreground-side persistence and the "what should we show" logic.
//
// Storage keys:
//   "d"   last good observation: {"aqi","p" pollutant,"a" area|null,"o" obs epoch,
//         "s" "an"|"om", "g" reporting agency|null, "f" fetch epoch,
//         "la","lo" location used, "lt" when that location fix was taken}
//   "r"   last fetch attempt:    {"t" epoch, "e" reason|null, "c" code|null, "w" warn|null}
//   "loc" [lat, lon, fix epoch]  freshest location seen by the foreground
//   "pq"  epoch a refresh was last requested; it is pending while newer than r.t
//   "pl"  [name, lat, lon] place name of the last AirNow reading, reused to
//         name Open-Meteo estimates (which have none) taken nearby
//
// Nothing here relies on deleteValue: onBackgroundData can run in a separate
// app instance, and the simulator showed a running glance still seeing keys
// that instance had deleted. Values are compared by timestamp instead.
(:glance)
module Store {
    const STALE_OBS = 7200;   // 2 h
    const PENDING_MAX = 900;  // a requested refresh that hasn't run in 15 min isn't "Updating" any more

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
        var hopeless = false; // retrying won't fix it (no key / bad key)
        // A failure counts if it is at least as recent as the good data.
        if (r instanceof Dictionary && r["e"] != null && (r["t"] as Number) >= (d["f"] as Number)) {
            why = reasonText(r["e"], r["c"]);
            hopeless = "nokey".equals(r["e"]) || ("http".equals(r["e"]) && r["c"] == 401);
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

        var updating = why != null && !hopeless && Sched.pending(r)
                && now - (Application.Storage.getValue("pq") as Number) < PENDING_MAX
                && System.getDeviceSettings().phoneConnected;
        var stale = why != null && !updating;

        var model = "om".equals(d["s"]);
        return {
            :aqi => aqi,
            :color => stale ? 0x7A7A7A : color(aqi),
            :cat => category(aqi),
            :catShort => categoryShort(aqi),
            :p => d["p"],
            // Open-Meteo has no place names: phone weather location, else coordinates
            :area => d["a"] != null ? d["a"] : (model ? placeOf(d) : null),
            :age => ago(obsAge),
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
        var key = Application.Properties.getValue("apiKey");
        var noKey = key == null || !(key instanceof String) || key.length() == 0;
        var fb = Application.Properties.getValue("useFallback") == true;
        var r = Application.Storage.getValue("r");
        if (noKey && !fb) {
            return "Add AirNow API key\nin app settings";
        }
        if (r instanceof Dictionary && r["e"] != null) {
            return "No data yet:\n" + reasonText(r["e"], r["c"]);
        }
        return noKey ? "Waiting for data\n(no key: estimate only)" : "Waiting for\nfirst update";
    }

    function reasonText(e, c) as String {
        if ("nophone".equals(e)) { return "no phone"; }
        if ("noloc".equals(e)) { return "no location"; }
        if ("nokey".equals(e)) { return "no API key"; }
        if ("nodata".equals(e)) { return "no monitors"; }
        if ("parse".equals(e)) { return "bad data"; }
        if ("http".equals(e)) {
            if (c == 401) { return "bad API key"; }
            if (c == 429) { return "rate limited"; }
            if (c == -300) { return "timeout"; }
            return "HTTP " + c;
        }
        return e.toString();
    }

    function ago(s as Number) as String {
        if (s < 0) { s = 0; }
        if (s < 3600) { return (s / 60) + "m ago"; }
        if (s < 172800) { return (s / 3600) + "h ago"; }
        return (s / 86400) + "d ago";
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
        if (a <= 300) { return "Very Unhealthy"; }
        return "Hazardous";
    }

    function categoryShort(a as Number) as String {
        if (a <= 50) { return "Good"; }
        if (a <= 100) { return "Moderate"; }
        if (a <= 150) { return "USG"; }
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
