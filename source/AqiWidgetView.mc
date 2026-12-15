import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

// Full-screen view, opened from the glance.
class AqiWidgetView extends WatchUi.View {

    function initialize() {
        View.initialize();
    }

    function onShow() as Void {
        Sched.onOpen();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var ctr = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        var s = Store.state();
        if (s == null) {
            dc.drawText(cx, h * 30 / 100, Graphics.FONT_SMALL, "AQI", ctr);
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 55 / 100, Graphics.FONT_XTINY, Store.setupHint(), ctr);
            return;
        }

        var color = s[:color] as Number;
        var stale = s[:stale] as Boolean;

        // category-colored arc across the top of the bezel (a bar on a
        // rectangular screen, like the Venu Sq 2 and X1)
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (Draw.round()) {
            dc.setPenWidth(h / 30);
            dc.drawArc(cx, h / 2, w / 2 - h / 40, Graphics.ARC_COUNTER_CLOCKWISE, 30, 150);
            dc.setPenWidth(1);
        } else {
            dc.fillRectangle(w / 8, h / 40, w - w / 4, h / 30);
        }

        // APPROVED SPACING (user, 2026-12-14), on every watch size; don't change
        // it when adjusting anything else:
        //   - The "US AQI", age, credit and badge lines: the credit line sits at
        //     79%; the lines above it are packed upward one XTINY line height
        //     apart (34 px on a 265); the badge goes 1 1/4 lines below it.
        //   - The category ("Good") sits a little farther above "US AQI" than
        //     those lines are from each other (1/5 of a line extra), so the
        //     screen reads as two halves: place / number / category on top,
        //     details below.
        //   - The number fills the space between the place name and the
        //     category, with equal gaps above and below (see drawNumber).
        var f = Graphics.FONT_XTINY;
        var hx = dc.getFontHeight(f);
        var sq = !Draw.round();          // rectangle: the corners are usable, so use more height
        var cy = h * (sq ? 82 : 79) / 100;  // credit
        var by = cy + hx + hx / 4;       // badge
        var ay = cy - hx;                // age · agency
        var py = ay - hx;                // US AQI · pollutant
        var hs = dc.getFontHeight(Graphics.FONT_SMALL);
        var caty = py - hx / 2 - hs / 2 - hx / 5; // category, with a slightly bigger gap below
        var areaY = h * (sq ? 11 : 19) / 100;

        // area (AirNow reporting area, or the place name for an estimate)
        var area = s[:area];
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, areaY, f, area != null ? Store.fit(dc, area as String, f, chord(w, h, areaY) - 16) : "", ctr);

        // big number: sized so its digits fill the space between the place
        // name and the category with equal gaps above and below. The gap and
        // the extra pixel above were tuned by eye on the 265 (416 px) and
        // scale with the screen: px(n) is n pixels on a 416 px screen.
        dc.setColor(stale ? 0x7A7A7A : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var dig = drawNumber(dc, cx, areaY + hx * 286 / 1000 + px(h, 1), // place name's baseline, +1 px
                   caty - hs * 319 / 1000,                    // top of the category's capitals
                   hx * 7 / 20 + px(h, 2), (s[:aqi] as Number).toString());

        // trend arrow right of the digits, in the category color: the AQI
        // rose or fell substantially in the last 2 to 3 hours (Store.trend)
        var tr = s[:trend] as Number;
        if (tr != 0) {
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            drawArrow(dc, dig[0] + px(h, 14), dig[1], dig[2] * 2 / 5, tr > 0);
        }

        // category, pollutant
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, caty, Graphics.FONT_SMALL, s[:cat] as String, ctr);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        // Large screens (416 px and up: the 265 and bigger) list the
        // pollutants an AirNow area measures, "Ozone 37 · PM2.5 22", as many
        // whole ones as fit, highest first (a number is never cut off);
        // otherwise, and for estimates, "US AQI · <pollutant>".
        var pw = chord(w, h, py) - 16;
        var pl = "US AQI · " + s[:p];
        var polls = s[:polls];
        if (w >= 416 && polls instanceof Array) {
            var t = polls[0] as String;
            for (var i = 1; i < polls.size(); i++) {
                var n = t + " · " + polls[i];
                if (dc.getTextWidthInPixels(n, f) > pw) {
                    break;
                }
                t = n;
            }
            if (t.find(" · ") != null) {
                pl = t;  // at least two fit
            }
        }
        dc.drawText(cx, py, f, Store.fit(dc, pl, f, pw), ctr);

        // "40m ago · <reporting agency>", trimmed to the round screen's width
        var age = s[:age] as String;
        if (s[:agency] instanceof String) {
            age += " · " + s[:agency];
        }
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, ay, f, Store.fit(dc, age, f, chord(w, h, ay) - 16), ctr);

        // "AirNow · preliminary" (AirNow data must be credited and marked
        // preliminary) or "Open-Meteo · estimate"
        dc.drawText(cx, cy, f, Store.fit(dc, s[:credit] as String, f, chord(w, h, cy) - 16), ctr);

        // page dots on the right edge: there's a second page (DOWN)
        var al = Store.today();
        var act = al != null && al[:action] as Boolean;
        Draw.dots(dc, 0, act ? al[:actColor] as Number : null);

        // "Stale: <reason>" (amber) or the softer "Updating" (blue); else, on
        // an AirNow Action Day, "Action Day" and a down arrow, in the forecast's color
        if (!stale && !(s[:updating] as Boolean) && act) {
            Draw.pill(dc, cx, by, "Action Day", al[:actColor] as Number, true);
        }
        if (stale || s[:updating] as Boolean) {
            var txt = Store.fit(dc, stale ? "Stale: " + s[:why] : "Updating", f, chord(w, h, by) - 24);
            var bw = dc.getTextWidthInPixels(txt, f) + 16;
            var bh = dc.getFontHeight(f);
            dc.setColor(stale ? 0xFFAA00 : 0x5AA9E6, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(cx - bw / 2, by - bh / 2, bw, bh, bh / 2);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, by, f, txt, ctr);
        }
    }

    // Draw `txt` so its digits sit between y0 and y1 with `gap` px above and
    // below. Uses the watch's own scalable number face where it has one (the
    // Fenix's Bionic, else Roboto), so the digits can be sized exactly;
    // otherwise FONT_NUMBER_HOT, centered on its digits.
    // Returns [right edge of the digits, their vertical middle, their height].
    hidden function drawNumber(dc as Graphics.Dc, cx as Number, y0 as Number, y1 as Number,
                               gap as Number, txt as String) as [Number, Number, Number] {
        var want = y1 - y0 - 2 * gap;      // digit height we want
        var cap = 0.711;                   // digit height / em size (Roboto)
        // no scalable font: the biggest fixed number font whose digits fit
        // (FONT_NUMBER_HOT is too tall on the Venu Sq 2)
        var fixed = [Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD];
        var font = fixed[fixed.size() - 1] as Graphics.FontType;
        for (var i = 0; i < fixed.size(); i++) {
            if (dc.getFontHeight(fixed[i]) / 1.176 * cap <= want) {
                font = fixed[i];
                break;
            }
        }
        var em = dc.getFontHeight(font) / 1.176;
        if (Graphics has :getVectorFont) {
            // A vector font's :size is its line height. Digit height as a share
            // of that, measured in the simulator: the Fenix's Bionic 0.49,
            // Roboto 0.59. Bionic first, so a watch keeps its own number face.
            var faces = ["BionicMedium", "RobotoRegular"];
            var caps = [0.49, 0.59];
            for (var i = 0; i < faces.size(); i++) {
                var vf = Graphics.getVectorFont({:face => faces[i], :size => (want / caps[i]).toNumber()});
                if (vf != null) {
                    font = vf;
                    cap = caps[i];
                    em = want / cap;
                    break;
                }
            }
        }
        // digits: baseline at y1 - gap, top at baseline - cap * em
        var base = y1 - gap - (want - cap * em) / 2;   // re-center if the font isn't exactly `want`
        dc.drawText(cx, base - Graphics.getFontAscent(font), font, txt, Graphics.TEXT_JUSTIFY_CENTER);
        var dh = (cap * em).toNumber();
        return [cx + dc.getTextWidthInPixels(txt, font) / 2, (base - dh / 2).toNumber(), dh];
    }

    // Solid arrow (a triangle on a short stem), `size` px tall, its left
    // edge at x and centered on y; points up when `up`.
    hidden function drawArrow(dc as Graphics.Dc, x as Number, y as Number, size as Number, up as Boolean) as Void {
        var hw = size * 9 / 20;          // half the head's width
        var head = size * 11 / 20;       // head height
        var sw = size / 7 + 1;           // stem width
        var top = y - size / 2;
        var bot = top + size;
        var mx = x + hw;
        if (up) {
            dc.fillPolygon([[mx, top], [x + 2 * hw, top + head], [x, top + head]]);
            dc.fillRectangle(mx - sw / 2, top + head - 1, sw, bot - top - head + 1);
        } else {
            dc.fillPolygon([[mx, bot], [x, bot - head], [x + 2 * hw, bot - head]]);
            dc.fillRectangle(mx - sw / 2, top, sw, bot - head - top + 1);
        }
    }

    // n pixels on a 416 px screen, scaled to this one (rounded, at least 1).
    hidden function px(h as Number, n as Number) as Number {
        var v = (n * h + 208) / 416;
        return v < 1 ? 1 : v;
    }

    // Width of a round screen at height y.
    hidden function chord(w as Number, h as Number, y as Number) as Number {
        if (!Draw.round()) {
            return Draw.chord(w, h, y);
        }
        var r = w / 2;
        var dy = y - h / 2;
        return (2 * Math.sqrt(r * r - dy * dy)).toNumber();
    }
}

class AqiWidgetDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onSelect() as Boolean {
        Sched.refreshSoon();
        return true;
    }
}
