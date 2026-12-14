import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.PersistedContent;
import Toybox.System;
import Toybox.Time;

// Background service. Runs on a temporal event; never asks for a GPS fix.
// It fetches, boils the response down to a few fields, and hands a small
// dictionary to the foreground with Background.exit().
//
// Exit payload:
//   "t" => fetch time (epoch s)
//   "e" => null on success, else a reason: "nophone" "noloc" "nokey" "http" "nodata" "parse"
//   "c" => HTTP / Communications response code (Number) or null
//   "w" => AirNow's failure reason when the Open-Meteo fallback was used instead
//   "d" => observation dict (see Store) or null
(:background)
class AqiServiceDelegate extends System.ServiceDelegate {

    hidden var _lat as Float = 0.0;
    hidden var _lon as Float = 0.0;
    hidden var _lt as Number = 0;   // when that location fix was taken
    hidden var _warn as String or Null = null;
    hidden var _warnCode as Number or Null = null;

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

        var key = Application.Properties.getValue("apiKey");
        if (key == null || !(key instanceof String) || key.length() == 0) {
            primaryFailed("nokey", null);
            return;
        }

        Communications.makeWebRequest(
            "https://www.airnowapi.org/aq/observation/current/ziplatlong/",
            {
                "format" => "application/json",
                "latitude" => _lat.format("%.4f"),
                "longitude" => _lon.format("%.4f"),
                "API_KEY" => key
            },
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onAirNow)
        );
    }

    // AirNow returns a top-level array, one row per pollutant (each from its
    // own nearest monitor). "No monitors in range" comes back as HTTP 200 with
    // a {"WebServiceError": [...]} object instead.
    function onAirNow(code as Number, data as Dictionary or String or ByteArray or PersistedContent.Iterator or Null) as Void {
        // Declared per the SDK signature, but AirNow's top-level JSON array arrives as an Array.
        var rows = data as Object or Null;
        data = null;
        if (code != 200) {
            primaryFailed(code == -104 || code == -2 ? "nophone" : "http", code);
            return;
        }
        if (!(rows instanceof Array)) {
            primaryFailed("nodata", code);
            return;
        }

        var best = null;
        var bestAqi = -1;
        var area = null;
        for (var i = 0; i < rows.size(); i++) {
            var row = rows[i];
            if (!(row instanceof Dictionary)) {
                continue;
            }
            var aqi = row["nowcastAQI"];
            if (aqi instanceof Float || aqi instanceof Double) {
                aqi = aqi.toNumber();
            }
            if (area == null && row["reportingAreaName"] instanceof String) {
                area = row["reportingAreaName"];
            }
            if (aqi instanceof Number && aqi > bestAqi) {
                bestAqi = aqi;
                best = row;
            }
        }
        rows = null; // free the parsed response before building the result

        if (best == null) {
            primaryFailed("nodata", code);
            return;
        }
        if (best["reportingAreaName"] instanceof String) {
            area = best["reportingAreaName"];
        } else if (area == null && best["siteName"] instanceof String) {
            area = best["siteName"];
        }
        var obs = Aqi.airNowObsTime(best["dateObserved"], best["hourObserved"], best["localTimeZone"]);
        if (obs == null) {
            primaryFailed("parse", code);
            return;
        }
        finish(null, code, {
            "aqi" => bestAqi,
            "p" => Aqi.pollutantLabel(best["parameterName"]),
            "a" => area,
            "o" => obs,
            "s" => "an",
            "g" => best["reportingAgency"] instanceof String ? best["reportingAgency"] : null
        });
    }

    // AirNow can't be used: try the Open-Meteo estimate if the user allows it.
    hidden function primaryFailed(reason as String, code as Number or Null) as Void {
        var fb = Application.Properties.getValue("useFallback");
        if (fb == true && !reason.equals("nophone")) {
            _warn = reason;
            _warnCode = code;
            Communications.makeWebRequest(
                "https://air-quality-api.open-meteo.com/v1/air-quality",
                {
                    "latitude" => _lat.format("%.4f"),
                    "longitude" => _lon.format("%.4f"),
                    "current" => "us_aqi,pm2_5",
                    "timezone" => "GMT"
                },
                {
                    :method => Communications.HTTP_REQUEST_METHOD_GET,
                    :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
                },
                method(:onOpenMeteo)
            );
            return;
        }
        finish(reason, code, null);
    }

    // {"current":{"time":"2026-12-14T01:00","interval":3600,"us_aqi":25,"pm2_5":9.3}, ...}
    function onOpenMeteo(code as Number, data as Dictionary or String or ByteArray or PersistedContent.Iterator or Null) as Void {
        if (code != 200 || !(data instanceof Dictionary) || !(data["current"] instanceof Dictionary)) {
            // Report the AirNow problem; it's the one the user can fix.
            finish(_warn, _warnCode, null);
            return;
        }
        var cur = data["current"] as Dictionary;
        var aqi = cur["us_aqi"];
        var obs = Aqi.isoUtcTime(cur["time"]);
        if (aqi == null || obs == null) {
            finish(_warn, _warnCode, null);
            return;
        }
        var pm = cur["pm2_5"];
        finish(null, code, {
            "aqi" => aqi.toNumber(),
            "p" => pm == null ? "PM2.5" : "PM2.5 " + pm.toFloat().format("%.0f") + "ug",
            "a" => Loc.place(_lat, _lon),
            "o" => obs,
            "s" => "om"
        });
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
        Background.exit({
            "t" => Time.now().value(),
            "e" => err,
            "c" => code,
            "w" => d != null ? _warn : null,
            "d" => d
        });
    }
}
