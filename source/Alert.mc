import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Lang;
import Toybox.Notifications;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;

// "AQI Alert": a full-screen notification (with the watch's usual vibration)
// the first time a fetched reading is Unhealthy (red, 151+) or worse after a
// day without one. With the "alertLevel" setting at orange, also the first time a reading is
// Unhealthy for Sensitive Groups (orange, 101+) after a day without one. The
// two levels are separate episodes: orange air that then turns red alerts
// again, and a red alert also covers orange. Never while the wearer is
// asleep: the alert is held and sent at the first fetch after waking, only if
// the air is still at that level. Estimates can trigger it too, and say so.
//
// Runs in the background service, which writes its own state:
//   "rt"  epoch of the latest red-or-worse reading
//   "ap"  true while an alert is owed (a new red episode not yet announced)
//   "st"  epoch of the latest orange-or-worse reading
//   "sp"  true while an orange alert is owed (only with alertLevel at orange)
(:background)
module Alert {
    const RED = 151;     // Unhealthy and worse
    const ORANGE = 101;  // Unhealthy for Sensitive Groups and worse
    const DAY = 86400;

    function check(d as Dictionary) as Void {
        var aqi = d["aqi"];
        if (!(aqi instanceof Number)) {
            return;
        }
        var now = Time.now().value();
        if (aqi >= RED) {
            var rt = Application.Storage.getValue("rt");
            if (!(rt instanceof Number) || now - rt > DAY) {
                Application.Storage.setValue("ap", true);   // a new red episode
            }
            Application.Storage.setValue("rt", now);
        }
        // "alertLevel": 0 off, 1 red or worse (the default), 2 orange or worse.
        // Red unless it reads 0 or 2: the value can read as null right after an
        // install or settings update.
        var level = Application.Properties.getValue("alertLevel");
        var sensitive = level == 2;
        if (aqi >= ORANGE) {
            var st = Application.Storage.getValue("st");
            if (sensitive && (!(st instanceof Number) || now - st > DAY)) {
                Application.Storage.setValue("sp", true);   // a new orange episode
            }
            Application.Storage.setValue("st", now);
        }
        if (level == 0) {
            clear("ap");  // nothing owed while alerts are off
            clear("sp");
            return;
        }
        if (!sensitive) {
            clear("sp");
        }
        var owed = (aqi >= RED && Application.Storage.getValue("ap") == true)
                || (aqi >= ORANGE && Application.Storage.getValue("sp") == true);
        if (owed && !asleep() && (Toybox has :Notifications)) {
            var place = name(d);
            var src = "om".equals(d["s"]) ? "Open-Meteo · estimate" : "AirNow · preliminary";
            // Watches show the title on the first screen and the body when opened;
            // the FR265 doesn't show the subtitle, so the title carries it all.
            var cat = category(aqi);
            // Garmin draws the text (always white); the icon is the one part we
            // can color, so its center shows the category's EPA color.
            Notifications.showNotification("AQI " + aqi + " " + cat, cat, {
                :icon => aqi > 300 ? Rez.Drawables.AlertHazardous
                       : (aqi > 200 ? Rez.Drawables.AlertVeryUnhealthy
                       : (aqi > 150 ? Rez.Drawables.AlertUnhealthy : Rez.Drawables.AlertSensitive)),
                :body => (place != null ? place + "\n" : "") + src,
                :dismissPrevious => true
            });
            if (aqi >= RED) {
                clear("ap");
            }
            clear("sp");  // any alert at orange or above covers the orange episode
        }
    }

    function clear(key as String) as Void {
        if (Application.Storage.getValue(key) == true) {
            Application.Storage.setValue(key, false);
        }
    }

    // Asleep if any of these say so: the watch is in Sleep Mode, Do Not
    // Disturb is on, or it's inside the user's sleep window (Garmin Connect
    // bedtime to wake time).
    function asleep() as Boolean {
        if (System.getDeviceSettings().doNotDisturb) {
            return true;
        }
        // isSleepMode is deprecated but still reported on the 265/265S.
        var info = ActivityMonitor.getInfo();
        if (info has :isSleepMode && info.isSleepMode == true) {
            return true;
        }
        if (!(Toybox has :UserProfile)) {
            return false;
        }
        var p = UserProfile.getProfile();
        if (p == null || p.sleepTime == null || p.wakeTime == null) {
            return false;
        }
        var s = p.sleepTime.value();
        var w = p.wakeTime.value();
        var i = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var t = (i.hour as Number) * 3600 + (i.min as Number) * 60 + (i.sec as Number);
        // the window usually wraps past midnight (e.g. 22:30 to 06:30)
        return s <= w ? (t >= s && t < w) : (t >= s || t < w);
    }

    function category(aqi as Number) as String {
        return aqi > 300 ? "Hazardous" : (aqi > 200 ? "Very Unhealthy"
             : (aqi > 150 ? "Unhealthy" : "Unhealthy for Sensitive Groups"));
    }

    // The reading's place, or for an estimate the last AirNow area if it's near.
    function name(d as Dictionary) as String or Null {
        if (d["a"] instanceof String) {
            return d["a"] as String;
        }
        var pl = Application.Storage.getValue("pl");
        if (pl instanceof Array && pl.size() >= 3 && d["la"] != null && d["lo"] != null
                && Loc.km(d["la"].toFloat(), d["lo"].toFloat(), pl[1].toFloat(), pl[2].toFloat()) < Loc.MOVED_KM) {
            return pl[0] as String;
        }
        return null;
    }
}
