import Toybox.Application;
import Toybox.Lang;
import Toybox.Time;

// Foreground-side persistence and the "what should we show" logic.
//
// Storage keys:
//   "d"   last good observation: {"aqi","p" pollutant,"a" area|null,"o" obs epoch,
//         "s" "an"|"om", "f" fetch epoch}
//   "r"   last fetch attempt:    {"t" epoch, "e" reason|null, "c" code|null, "w" warn|null}
//   "loc" [lat, lon, epoch]
(:glance)
module Store {
    const STALE_OBS = 7200; // 2 h

    function saveResult(data) as Void {
        if (!(data instanceof Dictionary)) {
            return;
        }
        var t = data["t"];
        Application.Storage.setValue("r", {"t" => t, "e" => data["e"], "c" => data["c"], "w" => data["w"]});
        var d = data["d"];
        if (d instanceof Dictionary) {
            d["f"] = t;
            Application.Storage.setValue("d", d);
        }
    }

    // What to draw. Returns null when there has never been any data
    // (caller shows setupHint()); otherwise a dictionary:
    //   :aqi :color :cat :catShort :p :area :age ("obs 40m ago")
    //   :stale (Boolean) :why (reason text or null) :model (Boolean)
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
        var stale = why != null || obsAge > STALE_OBS;
        if (why == null && stale) {
            why = "old data";
        }
        var model = "om".equals(d["s"]);
        return {
            :aqi => aqi,
            :color => stale ? 0x7A7A7A : color(aqi),
            :cat => category(aqi),
            :catShort => categoryShort(aqi),
            :p => d["p"],
            :area => model ? "model estimate" : d["a"],
            :age => "obs " + ago(obsAge),
            :stale => stale,
            :why => why,
            :model => model
        };
    }

    // No data ever: tell the user what to do instead of showing a zero.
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
        return noKey ? "Waiting for data\n(no key: model only)" : "Waiting for\nfirst update";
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

    // EPA AQI breakpoints and official colors
    function color(a as Number) as Number {
        if (a <= 50) { return 0x00E400; }
        if (a <= 100) { return 0xFFFF00; }
        if (a <= 150) { return 0xFF7E00; }
        if (a <= 200) { return 0xFF0000; }
        if (a <= 300) { return 0xA35DB5; } // official 8F3F97, lifted for black AMOLED
        return 0xB3002D;                   // official 7E0023, lifted likewise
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
}
