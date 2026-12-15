import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// The full view's two pages, in Garmin's page loop (DOWN / swipe up for the
// next, UP / swipe down back). No wrap: the first page is the reading.
class AqiPages extends WatchUi.ViewLoopFactory {
    function initialize() {
        ViewLoopFactory.initialize();
    }

    function getSize() as Number {
        return 2;
    }

    function getView(page as Number) as [WatchUi.ViewLoopFactory.Views] or [WatchUi.ViewLoopFactory.Views, WatchUi.ViewLoopFactory.Delegates] {
        return [page == 0 ? new AqiWidgetView() : new AqiDetailView(), new AqiWidgetDelegate()];
    }
}

// Second page: today and tomorrow. AirNow's forecast for each day (worst
// category, its pollutant, the forecast AQI when AirNow gives one), an
// Action Day, today's highest reading, whether an AQI Alert went out, and
// EPA's health guidance for today's worst category.
class AqiDetailView extends WatchUi.View {

    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var ctr = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var f = Graphics.FONT_XTINY;
        var fs = Graphics.FONT_SMALL;
        var hx = dc.getFontHeight(f);
        var hs = dc.getFontHeight(fs);

        var s = Store.state();
        var al = Store.today();
        if (s == null || al == null) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h / 2, f, Store.setupHint(), ctr);
            Draw.dots(dc, 1, null);
            return;
        }
        var act = al[:action] as Boolean;
        var ft = al[:today];
        var fm = al[:tomorrow];
        var model = s[:model] as Boolean;

        // ---- Today: worst category (forecast or readings), today's highest
        // reading, alert sent, the forecast's pollutant and AQI
        var sq = !Draw.round();  // rectangle: the corners are usable
        var tight = sq && h < 400;  // the Venu Sq 2: a short screen, so pack the page
        var y = h * (tight ? 5 : sq ? 11 : 17) / 100;
        var worst = al[:worst] as Number;
        if (worst == 0) {
            worst = Store.level(s[:aqi] as Number) + 1;
        }
        // today's worst category, in its color ("Tomorrow:" below makes the day clear;
        // a "Today:" label doesn't fit this high on a round screen)
        dc.setColor(Store.catColor(worst), Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, fs, Store.catName(worst), ctr);
        y += hs / 2 + hx / 2;
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, f, highLine(), ctr);
        y += hx;
        var sent = sentLine();
        if (sent != null) {
            dc.drawText(cx, y, f, sent, ctr);
            y += hx;
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, f, Store.fit(dc, forecastLine(ft, model), f, Draw.chord(w, h, y) - 24), ctr);
        y += hx;

        // ---- Tomorrow, on one line: "Tomorrow" in gray, the forecast in its color
        var lbl = "Tomorrow: ";
        var t;
        var tc = Graphics.COLOR_LT_GRAY;
        var maxW = Draw.chord(w, h, y) - 24;
        var lw = dc.getTextWidthInPixels(lbl, f);
        if (fm != null) {
            // as much as fits, dropping detail rather than cutting words:
            // "Moderate · Ozone 85", "Moderate · Ozone", "Moderate"
            var e = fm as Array;
            var c = e[1] as Number;
            tc = Store.catColor(c);
            var tact = e.size() >= 5 && e[4] == 1 ? " · Action Day" : "";
            var name = Store.catName(c);
            var opts = [name + forecastDetail(e) + tact, name + forecastDetail(e), name + tact,
                        name + (e.size() >= 3 && e[2] instanceof String ? " · " + Aqi.pollutantLabel(e[2]) : ""), name];
            t = name;
            for (var i = 0; i < opts.size(); i++) {
                if (dc.getTextWidthInPixels(opts[i], f) <= maxW - lw) {
                    t = opts[i];
                    break;
                }
            }
        } else {
            t = model ? "no forecast" : "no forecast yet";
        }
        t = Store.fit(dc, t, f, maxW - lw);
        var x0 = cx - (lw + dc.getTextWidthInPixels(t, f)) / 2;
        var lft = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0, y, f, lbl, lft);
        dc.setColor(tc, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + lw, y, f, t, lft);
        y += hx + (tight ? hx / 4 : hx / 2);  // a blank half line between today's facts and the rest

        // ---- an Action Day pill, then EPA guidance for today's worst category
        if (act) {
            Draw.pill(dc, cx, y, "Action Day", al[:actColor] as Number, false);
            y += hx + hx / 4;
        }
        y -= hx / 2;

        // as many lines of guidance as fit
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        Draw.wrap(dc, guidance(worst), f, y, h * (sq ? 97 : 93) / 100);

        Draw.dots(dc, 1, act ? al[:actColor] as Number : null);
    }

    // "Forecast: Ozone 162", "Forecast: Ozone", "No AirNow forecast today"
    hidden function forecastLine(ft, model as Boolean) as String {
        if (ft == null) {
            return model ? "Estimate: no forecast" : "No AirNow forecast today";
        }
        var e = ft as Array;
        var det = forecastDetail(e);
        // the category is the big line above, unless today's readings were worse
        return "Forecast" + (det.length() > 0 ? det : " " + Store.catName(e[1] as Number));
    }

    // " · Ozone 162" / " · Ozone" / ""
    hidden function forecastDetail(e as Array) as String {
        if (e.size() < 3 || !(e[2] instanceof String)) {
            return "";
        }
        return " · " + Aqi.pollutantLabel(e[2]) + (e.size() >= 4 && e[3] instanceof Number ? " " + e[3] : "");
    }

    // "Worst today: 162" from today's readings (Store "dm"), or "none yet"
    hidden function highLine() as String {
        var dm = Application.Storage.getValue("dm");
        if (!(dm instanceof Array) || dm.size() < 2 || dm[0] != Store.ymd(Time.now())) {
            return "Worst today: none yet";
        }
        return "Worst today: " + dm[1];
    }

    // "AQI Alert sent 2:10 PM" when one went out today
    hidden function sentLine() as String or Null {
        var at = Application.Storage.getValue("al");
        if (!(at instanceof Number) || at == 0) {
            return null;
        }
        var m = new Time.Moment(at);
        if (Store.ymd(m) != Store.ymd(Time.now())) {
            return null;
        }
        var i = Gregorian.info(m, Time.FORMAT_SHORT);
        var hr = i.hour as Number;
        var t;
        if (System.getDeviceSettings().is24Hour) {
            t = hr.format("%02d") + ":" + (i.min as Number).format("%02d");
        } else {
            t = (hr % 12 == 0 ? 12 : hr % 12) + ":" + (i.min as Number).format("%02d") + (hr < 12 ? " AM" : " PM");
        }
        return "AQI Alert sent " + t;
    }

    // EPA's health guidance by category (AirNow's Air Quality Guide), shortened
    hidden function guidance(c as Number) as String {
        if (c <= 1) { return "Good air. A great day to be active outside."; }
        if (c == 2) { return "Unusually sensitive people: consider less long or heavy exertion."; }
        if (c == 3) { return "Sensitive groups: reduce long or heavy exertion outside."; }
        if (c == 4) { return "Reduce long or heavy exertion outside. Sensitive groups: avoid it."; }
        if (c == 5) { return "Avoid long or heavy exertion outside. Sensitive groups: avoid all exertion."; }
        return "Everyone: avoid all physical activity outside.";
    }
}

// Drawing helpers shared by the two pages.
module Draw {
    function round() as Boolean {
        return System.getDeviceSettings().screenShape == System.SCREEN_SHAPE_ROUND;
    }

    // Page dots on the right edge, one per page, the current one filled.
    // `alertColor`: the second page's dot takes it on an Action Day.
    function dots(dc as Graphics.Dc, page as Number, alertColor as Number or Null) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var r = px(h, 5);
        var x = w - px(h, 14);
        for (var i = 0; i < 2; i++) {
            var y = h / 2 + (i == 0 ? -1 : 1) * px(h, 9);
            var c = i == 1 && alertColor != null ? alertColor : Graphics.COLOR_LT_GRAY;
            if (i == page) {
                c = i == 1 && alertColor != null ? alertColor : Graphics.COLOR_WHITE;
            }
            dc.setColor(c, Graphics.COLOR_TRANSPARENT);
            if (i == page || (i == 1 && alertColor != null)) {
                dc.fillCircle(x, y, r);
            } else {
                dc.setPenWidth(px(h, 2));
                dc.drawCircle(x, y, r);
                dc.setPenWidth(1);
            }
        }
    }

    // Centered pill; `arrow` adds a small down-pointing triangle after the text.
    function pill(dc as Graphics.Dc, cx as Number, y as Number, txt as String, bg as Number, arrow as Boolean) as Void {
        var f = Graphics.FONT_XTINY;
        var bh = dc.getFontHeight(f);
        var tw = dc.getTextWidthInPixels(txt, f);
        var aw = arrow ? bh / 2 : 0;
        var gap = arrow ? bh / 4 : 0;
        var bw = tw + gap + aw + 16;
        var x0 = cx - bw / 2;
        dc.setColor(bg, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x0, y - bh / 2, bw, bh, bh / 2);
        dc.setColor(Store.ink(bg), Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + 8, y, f, txt, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        if (arrow) {
            var ax = x0 + 8 + tw + gap;
            var ah = aw * 3 / 5;
            dc.fillPolygon([[ax, y - ah / 2], [ax + aw, y - ah / 2], [ax + aw / 2, y + ah / 2]]);
        }
    }

    // Word-wrap `txt` centered from y0 down, one line per font height, each
    // as wide as the round screen allows there; stops (with "...") at y1.
    function wrap(dc as Graphics.Dc, txt as String, f as Graphics.FontType, y0 as Number, y1 as Number) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var lh = dc.getFontHeight(f);
        var words = [] as Array<String>;
        var rest = txt;
        var sp = rest.find(" ");
        while (sp != null) {
            words.add(rest.substring(0, sp) as String);
            rest = rest.substring(sp + 1, null) as String;
            sp = rest.find(" ");
        }
        words.add(rest);
        var y = y0 + lh / 2;
        var i = 0;
        while (i < words.size() && y + lh / 2 <= y1) {
            var maxW = chord(w, h, y) - 28;
            var line = words[i];
            i++;
            while (i < words.size() && dc.getTextWidthInPixels(line + " " + words[i], f) <= maxW) {
                line += " " + words[i];
                i++;
            }
            if (i < words.size() && y + lh + lh / 2 > y1) {
                line = Store.fit(dc, line + " " + words[i], f, maxW);
            }
            dc.drawText(w / 2, y, f, line, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            y += lh;
        }
    }

    // n pixels on a 416 px screen, scaled to this one (rounded, at least 1).
    function px(h as Number, n as Number) as Number {
        var v = (n * h + 208) / 416;
        return v < 1 ? 1 : v;
    }

    // Width of a round screen at height y.
    // Width of the screen at height y: the circle's chord. On a rectangular
    // screen, all of it less a small margin, or room for the page dots on
    // the lines beside them; plus the 24 px that callers take off for a
    // round screen's curve, which a rectangle doesn't have.
    function chord(w as Number, h as Number, y as Number) as Number {
        if (!round()) {
            var dy = y - h / 2;
            return 24 + (dy > -px(h, 40) && dy < px(h, 40) ? w - 2 * px(h, 20) : w - px(h, 28));
        }
        var r = w / 2;
        var dy = y - h / 2;
        var q = r * r - dy * dy;
        return q <= 0 ? 0 : (2 * Math.sqrt(q)).toNumber();
    }
}
