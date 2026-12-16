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
//   "bo"  true while an "Air is better" notice is owed (an alert went out)
//   "bt"  epoch of the first reading of the current run below the alert level, or 0
//   "al"  epoch the last alert went out (the second screen says "AQI Alert sent 2:10 PM")
//   "fw"  [yyyymmdd, category]: the day a forecast alert warned about, and how bad
//
// "Air is better" (betterNotice, off by default): after an alert, a notice once
// the reading is below the alert level and the air should stay that way:
// AirNow's forecast for tomorrow, and before evening for today too, is below
// the alert level. A forecast covers a whole day (usually its peak), so a good
// morning reading on a day forecast bad doesn't count. With no forecast for
// tomorrow (about a third of areas, and every estimate), it waits for 3 hours
// of readings below the level instead. Held during sleep, like the alert. The
// notice ends the episode, so the next bad reading alerts again right away.
(:background)
module Alert {
    // Set when this run showed a notification: the service then waits a
    // moment before Background.exit() (AqiService.finish), so the watch
    // has time to take the notification before the service stops.
    var sent as Boolean = false;

    const RED = 151;     // Unhealthy and worse
    const ORANGE = 101;  // Unhealthy for Sensitive Groups and worse
    const DAY = 86400;
    const SETTLE = 10800;   // no forecast: 3 hours below the alert level
    const EVENING = 18;     // from 6 p.m. local, today's forecast peak has passed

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
            clear("bo");
            return;
        }
        if (!sensitive) {
            clear("sp");
        }
        var owed = (aqi >= RED && Application.Storage.getValue("ap") == true)
                || (aqi >= ORANGE && Application.Storage.getValue("sp") == true);
        // Warned yesterday that today would be this bad (forecast alert): no
        // second alert for it today, unless the air is worse than warned.
        var fw = Application.Storage.getValue("fw");
        if (owed && fw instanceof Array && fw.size() >= 2 && fw[0] == ymd(Time.now())
                && cat6(aqi) <= (fw[1] as Number)) {
            if (aqi >= RED) {
                clear("ap");
            }
            clear("sp");
            Application.Storage.setValue("bo", true);  // the bad day came: "Air is better" may follow
            Application.Storage.setValue("bt", 0);
            return;
        }
        if (owed && !asleep() && (Toybox has :Notifications)) {
            var place = name(d);
            var src = "om".equals(d["s"]) ? "Open-Meteo · estimate" : "AirNow · preliminary";
            // Watches show the title on the first screen and the body when opened;
            // the FR265 doesn't show the subtitle, so the title carries it all.
            var cat = category(aqi);
            // Garmin draws the text (always white); the icon is the one part we
            // can color, so its center shows the category's EPA color.
            sent = true;
            Notifications.showNotification("AQI " + aqi + " " + cat, cat, {
                :icon => aqi > 300 ? Rez.Drawables.AlertHazardous
                       : (aqi > 200 ? Rez.Drawables.AlertVeryUnhealthy
                       : (aqi > 150 ? Rez.Drawables.AlertUnhealthy : Rez.Drawables.AlertSensitive)),
                :body => (place != null ? place + "\n" : "") + src,
                :data => 1,  // opening it starts the app on the second page
            :actions => [{:label => "Details", :data => 1}],
            :dismissPrevious => true
            });
            Application.Storage.setValue("al", now);  // shown on the second screen
            if (aqi >= RED) {
                clear("ap");
            }
            clear("sp");  // any alert at orange or above covers the orange episode
            Application.Storage.setValue("bo", true);  // an "Air is better" notice may follow
            Application.Storage.setValue("bt", 0);
            return;
        }
        if (forecast(d, aqi, sensitive ? 3 : 4, now)) {
            return;
        }
        better(d, aqi, sensitive ? ORANGE : RED, now);
    }

    // Forecast alert (forecastAlert, on by default): AirNow's forecast says
    // tomorrow reaches the alert level and today wasn't already bad (no
    // reading or forecast at the level today, no Action Day). Once per
    // forecast day ("fw" = [that day, its category]); never on a day an
    // alert already went out; held during sleep. True when it went out.
    function forecast(d as Dictionary, aqi as Number, thr as Number, now as Number) as Boolean {
        if (Application.Properties.getValue("forecastAlert") == false) {
            return false;
        }
        var fc = d["fc"];
        if (!(fc instanceof Array)) {
            return false;
        }
        var today = ymd(Time.now());
        var tomorrow = ymd(Time.now().add(new Time.Duration(86400)));
        var ft = null;
        var fm = null;
        for (var i = 0; i < fc.size(); i++) {
            var e = fc[i];
            if (e instanceof Array && e.size() >= 2 && e[0] instanceof Number && e[1] instanceof Number) {
                if (e[0] == today) {
                    ft = e;
                } else if (e[0] == tomorrow) {
                    fm = e;
                }
            }
        }
        if (fm == null || (fm[1] as Number) < thr) {
            return false;
        }
        // today already bad (a reading or forecast at the level, an Action Day)? then the day's own alert covers it
        if (cat6(aqi) >= thr || (ft != null && ((ft[1] as Number) >= thr || (ft.size() >= 5 && ft[4] == 1)))) {
            return false;
        }
        var last = Application.Storage.getValue(thr == 3 ? "st" : "rt");
        if (last instanceof Number && last > 0 && ymd(new Time.Moment(last)) == today) {
            return false;
        }
        var al = Application.Storage.getValue("al");
        if (al instanceof Number && al > 0 && ymd(new Time.Moment(al)) == today) {
            return false;  // at most one alert a day
        }
        var fw = Application.Storage.getValue("fw");
        if (fw instanceof Array && fw.size() >= 1 && fw[0] == tomorrow) {
            return false;  // already warned
        }
        if (asleep() || !(Toybox has :Notifications)) {
            return false;  // held; tried again at the next fetch
        }
        var c = fm[1] as Number;
        var n = fm.size() >= 4 && fm[3] instanceof Number ? fm[3] as Number : null;
        var p = fm.size() >= 3 && fm[2] instanceof String ? Aqi.pollutantLabel(fm[2]) : null;
        var cn = catText(c);
        var place = name(d);
        // FR265: the title shows first, the body when opened
        sent = true;
        Notifications.showNotification("Tomorrow: " + cn + (n != null ? " " + n : ""), cn, {
            :icon => c >= 6 ? Rez.Drawables.AlertHazardous
                   : (c == 5 ? Rez.Drawables.AlertVeryUnhealthy
                   : (c == 4 ? Rez.Drawables.AlertUnhealthy : Rez.Drawables.AlertSensitive)),
            :body => "Forecast " + cn + (p != null ? " · " + p : "") + (n != null ? " " + n : "")
                    + "\n" + (place != null ? place + "\n" : "") + "AirNow forecast",
            :data => 1,  // opening it starts the app on the second page
            :actions => [{:label => "Details", :data => 1}],
            :dismissPrevious => true
        });
        Application.Storage.setValue("fw", [tomorrow, c]);
        Application.Storage.setValue("al", now);
        return true;
    }

    // EPA category of an AQI, 1 Good to 6 Hazardous
    function cat6(aqi as Number) as Number {
        return aqi > 300 ? 6 : (aqi > 200 ? 5 : (aqi > 150 ? 4 : (aqi > 100 ? 3 : (aqi > 50 ? 2 : 1))));
    }

    function catText(c as Number) as String {
        return c >= 6 ? "Hazardous" : (c == 5 ? "Very Unhealthy" : (c == 4 ? "Unhealthy"
             : (c == 3 ? "Unhealthy for Sensitive Groups" : (c == 2 ? "Moderate" : "Good"))));
    }

    // "Air is better": see the header.
    function better(d as Dictionary, aqi as Number, thr as Number, now as Number) as Void {
        if (Application.Storage.getValue("bo") != true) {
            return;
        }
        if (aqi >= thr) {
            Application.Storage.setValue("bt", 0);
            return;
        }
        var bt = Application.Storage.getValue("bt");
        if (!(bt instanceof Number) || bt == 0) {
            bt = now;
            Application.Storage.setValue("bt", now);
        }
        var ok = forecastOk(d["fc"], thr == ORANGE ? 3 : 4);
        if (ok == null) {
            ok = now - bt >= SETTLE;
        }
        if (!ok) {
            return;
        }
        if (Application.Properties.getValue("betterNotice") != true) {
            clear("bo");  // off: nothing owed, and the episode runs its usual day
            return;
        }
        if (asleep() || !(Toybox has :Notifications)) {
            return;  // held; sent at the first fetch after waking if still better
        }
        var place = name(d);
        var src = "om".equals(d["s"]) ? "Open-Meteo · estimate" : "AirNow · preliminary";
        var cat = aqi > 100 ? "Unhealthy for Sensitive Groups" : (aqi > 50 ? "Moderate" : "Good");
        sent = true;
        Notifications.showNotification("AQI " + aqi + " Air is better", cat, {
            :icon => aqi > 100 ? Rez.Drawables.AlertSensitive
                   : (aqi > 50 ? Rez.Drawables.AlertModerate : Rez.Drawables.AlertGood),
            :body => cat + "\n" + (place != null ? place + "\n" : "") + src,
            :data => 1,  // opening it starts the app on the second page
            :actions => [{:label => "Details", :data => 1}],
            :dismissPrevious => true
        });
        clear("bo");
        // the episode is over: the next bad reading alerts again right away
        Application.Storage.setValue("rt", 0);
        Application.Storage.setValue("st", 0);
    }

    // Does AirNow's forecast say the air stays below the alert category?
    // true / false, or null when there's no forecast for tomorrow to go by.
    function forecastOk(fc, cat as Number) as Boolean or Null {
        if (!(fc instanceof Array)) {
            return null;
        }
        var today = ymd(Time.now());
        var tomorrow = ymd(Time.now().add(new Time.Duration(86400)));
        var tc = null;
        var mc = null;
        for (var i = 0; i < fc.size(); i++) {
            var e = fc[i];
            if (e instanceof Array && e.size() >= 2 && e[0] instanceof Number && e[1] instanceof Number) {
                if (e[0] == today) {
                    tc = e[1];
                } else if (e[0] == tomorrow) {
                    mc = e[1];
                }
            }
        }
        var hour = Gregorian.info(Time.now(), Time.FORMAT_SHORT).hour as Number;
        if (hour < EVENING && tc != null && tc >= cat) {
            return false;  // today's peak is still to come
        }
        if (mc == null) {
            return null;
        }
        return mc < cat;
    }

    function ymd(m as Time.Moment) as Number {
        var i = Gregorian.info(m, Time.FORMAT_SHORT);
        return (i.year as Number) * 10000 + (i.month as Number) * 100 + (i.day as Number);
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
