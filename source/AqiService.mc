import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Notifications;
import Toybox.Math;
import Toybox.PersistedContent;
import Toybox.System;
import Toybox.Time;

// Background service. Runs on a temporal event; never asks for a GPS fix.
// It fetches, boils the response down to a few fields, and hands a small
// dictionary to the foreground with Background.exit().
//
// Exit payload:
//   "t" => fetch time (epoch s)
//   "e" => null on success, else a reason: "nophone" "noloc" "http" "nodata" "server"
//          "outside" (no AirNow area near, and outside the US: Canada, Mexico)
//          "noest" (outside the US, and the Open-Meteo estimate was 0 from both models)
//   "c" => HTTP / Communications response code (Number) or null
//   "w" => AirNow's failure reason when the Open-Meteo fallback was used instead
//   "d" => observation dict (see Store) or null
(:background)
module Server {
    // The AQI Near Me server (server/ in this repo): AirNow's current readings,
    // by grid cell. No API key. See server/README.md.
    const URL = "https://aqi-near-me.aqi-near-me-server.workers.dev/v1/cell";
    // The Open-Meteo estimate by grid cell, for "never send my location to a third party".
    const OM_URL = "https://aqi-near-me.aqi-near-me-server.workers.dev/v1/om";
    // Grid cell, about 14 miles a side. Must match server/src/airnow.js.
    const CELL_LAT = 0.2;
    const CELL_LON = 0.25;
    // Areas farther than this aren't "near" (the server uses the same limit).
    const LIMIT_KM = 80.0;
    // The server's copy of AirNow's file is older than this: report "server error".
    const STALE = 7200;
    // Answers "ok" after ?s= seconds, at most 5 (server/src/index.js
    // /v1/wait): fetched only to wait after a notification (see finish).
    const WAIT_URL = "https://aqi-near-me.aqi-near-me-server.workers.dev/v1/wait";
    const WAIT_S = 5;
}

(:background)
class AqiServiceDelegate extends System.ServiceDelegate {

    hidden var _lat as Float = 0.0;
    hidden var _lon as Float = 0.0;
    hidden var _lt as Number = 0;   // when that location fix was taken
    hidden var _warn as String or Null = null;
    hidden var _warnCode as Number or Null = null;
    hidden var _global as Boolean = false;  // asked Open-Meteo's worldwide model (see onOpenMeteo)
    hidden var _exit as Dictionary or Null = null;  // held while waiting after a notification
    hidden var _holdUntil as Number = 0;  // wait until this time (epoch s) before exiting
    hidden var _holds as Number = 0;      // requests made while waiting
    hidden var _seen as Boolean = false;  // Garmin reported back on our notification (see onSeen)

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        // A "refresh soon" one-shot replaces the hourly schedule; put it back.
        Sched.ensureHourly();

        var loc = Loc.get();
        if (loc == null) {
            finish("noloc", null, null);
            return;
        }
        _lat = loc[0];
        _lon = loc[1];
        _lt = loc[2];

        if (!System.getDeviceSettings().phoneConnected) {
            finish("nophone", null, null);
            return;
        }

        // Only the grid cell leaves the watch; the nearest area is picked here.
        Communications.makeWebRequest(
            Server.URL,
            {
                "y" => Math.floor(_lat / Server.CELL_LAT).toNumber(),
                "x" => Math.floor(_lon / Server.CELL_LON).toNumber()
            },
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onCell)
        );
    }

    // {"t": file time, "a": [[name, lat, lon, aqi, pollutant, observed epoch, agency,
    //   forecast, pollutants], ...]}
    // The AQI is AirNow's value for the reporting area, passed on unchanged.
    function onCell(code as Number, data as Dictionary or String or ByteArray or PersistedContent.Iterator or Null) as Void {
        if (code != 200) {
            primaryFailed(code == -104 || code == -2 ? "nophone" : "http", code);
            return;
        }
        var ft = data instanceof Dictionary ? data["t"] : null;
        if (ft instanceof Number && Time.now().value() - ft > Server.STALE) {
            data = null;
            primaryFailed("server", code);
            return;
        }
        var rows = data instanceof Dictionary ? data["a"] : null;
        data = null;
        if (!(rows instanceof Array)) {
            primaryFailed("http", code);
            return;
        }
        var best = null;
        var bestKm = Server.LIMIT_KM;
        for (var i = 0; i < rows.size(); i++) {
            var r = rows[i];
            if (!(r instanceof Array) || r.size() < 7 || !(r[3] instanceof Number) || !(r[5] instanceof Number)
                    || r[1] == null || r[2] == null) {
                continue;
            }
            var k = Loc.km(_lat, _lon, r[1].toFloat(), r[2].toFloat());
            if (k < bestKm) {
                bestKm = k;
                best = r;
            }
        }
        rows = null;
        if (best == null) {
            primaryFailed("nodata", code);
            return;
        }
        finish(null, code, {
            "aqi" => best[3],
            "p" => Aqi.pollutantLabel(best[4]),
            "a" => best[0] instanceof String ? best[0] : null,
            "o" => best[5],
            "s" => "an",
            "g" => best[6] instanceof String ? best[6] : null,
            // AirNow forecast for this area: [[yyyymmdd, category 1-6], ...] (Alert.better)
            "fc" => best.size() > 7 && best[7] instanceof Array ? best[7] : null,
            // every pollutant's AQI for this area, highest first: [[pollutant, aqi], ...]
            "ps" => best.size() > 8 && best[8] instanceof Array ? best[8] : null
        });
    }

    // AirNow can't be used: try the Open-Meteo estimate if the user allows it.
    hidden function primaryFailed(reason as String, code as Number or Null) as Void {
        // No AirNow area near is a gap in the US, but the normal case in
        // Canada and Mexico, where the estimate is the answer.
        if (reason.equals("nodata") && !Loc.inUS(_lat, _lon)) {
            reason = "outside";
        }
        var fb = Application.Properties.getValue("useFallback");
        if (fb == true && !reason.equals("nophone")) {
            _warn = reason;
            _warnCode = code;
            if (Application.Properties.getValue("estimateVia") == 1) {
                viaServer();
            } else {
                openMeteo();
            }
            return;
        }
        finish(reason, code, null);
    }

    // "Never send my location to a third party": the estimate for the grid
    // cell, through this app's server (server/src/om.js). Only the cell
    // leaves the watch, as for AirNow.
    hidden function viaServer() as Void {
        Communications.makeWebRequest(
            Server.OM_URL,
            {
                "y" => Math.floor(_lat / Server.CELL_LAT).toNumber(),
                "x" => Math.floor(_lon / Server.CELL_LON).toNumber()
            },
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onServerOm)
        );
    }

    // {"t": epoch of the hour, "aqi": 47, "pm": 4.9}, or {"e": "noest"} (HTTP 200)
    function onServerOm(code as Number, data as Dictionary or String or ByteArray or PersistedContent.Iterator or Null) as Void {
        if (code == 200 && data instanceof Dictionary && "noest".equals(data["e"])
                && "outside".equals(_warn)) {
            finish("noest", code, null);
            return;
        }
        if (code != 200 || !(data instanceof Dictionary) || !(data["aqi"] instanceof Number)
                || !(data["t"] instanceof Number)) {
            omFailed(code);
            return;
        }
        var pm = data["pm"];
        finish(null, code, {
            "aqi" => data["aqi"],
            "p" => pm == null ? "PM2.5" : "PM2.5 " + pm.toFloat().format("%.0f") + "ug",
            "a" => Loc.place(_lat, _lon),
            "o" => data["t"],
            "s" => "om"
        });
    }

    // Open-Meteo picks its best model for the place ("auto"); after a reading
    // of exactly 0, the worldwide one (CAMS global) instead.
    hidden function openMeteo() as Void {
        var q = {
            "latitude" => _lat.format("%.4f"),
            "longitude" => _lon.format("%.4f"),
            "current" => "us_aqi,pm2_5",
            "timezone" => "GMT"
        };
        if (_global) {
            q["domains"] = "cams_global";
        }
        Communications.makeWebRequest(
            "https://air-quality-api.open-meteo.com/v1/air-quality",
            q,
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onOpenMeteo)
        );
    }

    // {"current":{"time":"2026-12-14T01:00","interval":3600,"us_aqi":25,"pm2_5":9.3}, ...}
    function onOpenMeteo(code as Number, data as Dictionary or String or ByteArray or PersistedContent.Iterator or Null) as Void {
        if (code != 200 || !(data instanceof Dictionary) || !(data["current"] instanceof Dictionary)) {
            omFailed(code);
            return;
        }
        var cur = data["current"] as Dictionary;
        var aqi = cur["us_aqi"];
        var obs = Aqi.isoUtcTime(cur["time"]);
        if (aqi == null || obs == null) {
            omFailed(code);
            return;
        }
        var pm = cur["pm2_5"];
        // Exactly 0 is a model outage, not clean air: in Dec 2026 the European
        // model (CAMS Europe) returned 0 everywhere for days, while the
        // worldwide model still had real values. Ask that one once.
        if (aqi.toNumber() == 0 && (pm == null || pm.toFloat() == 0.0)) {
            if (!_global) {
                _global = true;
                openMeteo();
            } else if ("outside".equals(_warn)) {
                finish("noest", code, null);   // the estimate is the only source here
            } else {
                finish(_warn, _warnCode, null);
            }
            return;
        }
        finish(null, code, {
            "aqi" => aqi.toNumber(),
            "p" => pm == null ? "PM2.5" : "PM2.5 " + pm.toFloat().format("%.0f") + "ug",
            "a" => Loc.place(_lat, _lon),
            "o" => obs,
            "s" => "om"
        });
    }

    // The estimate failed too. Report the AirNow problem, the one the user
    // can fix; but outside the US the estimate is the only source, so its
    // own failure is the one to report.
    hidden function omFailed(code as Number) as Void {
        if ("outside".equals(_warn)) {
            finish(code == -104 || code == -2 ? "nophone" : "http", code, null);
        } else {
            finish(_warn, _warnCode, null);
        }
    }

    hidden function finish(err as String or Null, code as Number or Null, d as Dictionary or Null) as Void {
        if (d != null) {
            // where (and as of when) this reading is for: drives the
            // "moved" and "old location" checks in the foreground
            d["la"] = _lat;
            d["lo"] = _lon;
            d["lt"] = _lt;
            // AQI Alert: a failure here must never cost the reading itself
            try {
                Alert.check(d);
            } catch (ex) {
            }
        }
        // Watch-face complications: the new reading, or the stored one (its age moves on)
        Comp.publish(d);
        var out = {
            "t" => Time.now().value(),
            "e" => err,
            "c" => code,
            "w" => d != null ? _warn : null,
            "d" => d
        };
        // After a notification, wait up to HOLD_SECS before exiting: the
        // service stops at exit, and a notification sent just before it may
        // be lost (on an FR265, a 1-second wait wasn't enough and 5 seconds
        // was; 10 leaves room for slower watches). A background service
        // can't sleep or use a Timer, so it waits on the server's /v1/wait,
        // which answers after 5 seconds: two requests cover the wait. Nothing
        // about the watch is sent. If a request comes back early (an older
        // server, an error), it asks again until the time is up, at most
        // HOLD_MAX requests, well inside the ~30 s a background run gets. It stops early if Garmin reports back on the
        // notification (dismissed or chosen), which proves it was shown.
        // Alerts are once a day at most.
        if (Alert.sent) {
            _exit = out;
            _holdUntil = Time.now().value() + HOLD_SECS;
            if (Toybox has :Notifications) {
                try {
                    Notifications.registerForNotificationMessages(method(:onSeen));
                } catch (ex) {
                }
            }
            if (hold()) {
                return;
            }
        }
        Background.exit(out);
    }

    const HOLD_SECS = 10;
    const HOLD_MAX = 80;  // a safety cap: the clock normally ends the wait first

    // Start one waiting request; false if it couldn't start.
    hidden function hold() as Boolean {
        try {
            Communications.makeWebRequest(Server.WAIT_URL, {"s" => Server.WAIT_S}, {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_TEXT_PLAIN
            }, method(:onHold));
            _holds++;
            return true;
        } catch (ex) {
            return false;
        }
    }

    function onHold(code as Number, data as Dictionary or String or ByteArray or PersistedContent.Iterator or Null) as Void {
        if (!_seen && Time.now().value() < _holdUntil && _holds < HOLD_MAX && hold()) {
            return;
        }
        Background.exit(_exit);
    }

    // Garmin reports what happened to a notification it showed (dismissed,
    // or an action chosen): evidence it was shown, so the wait can end.
    function onSeen(m as Notifications.NotificationMessage) as Void {
        _seen = true;
    }
}
