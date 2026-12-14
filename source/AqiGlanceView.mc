import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

(:glance)
class AqiGlanceView extends WatchUi.GlanceView {

    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        var fBig = Graphics.FONT_TINY;
        var fSm = Graphics.FONT_XTINY;
        var hBig = dc.getFontHeight(fBig);
        var hSm = dc.getFontHeight(fSm);
        var x = 12;
        var maxX = w; // text is trimmed with "..." only past the glance's own width

        var s = Store.state();
        if (s == null) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(0, h / 2, fSm, "AQI  " + Store.setupHint(),
                        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var color = s[:color] as Number;
        var stale = s[:stale] as Boolean;

        // category color bar on the left edge
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(0, h / 2 - (h * 3 / 8), 6, h * 3 / 4, 3);

        var three = h >= hBig + 2 * hSm;
        var y = three ? (h - hBig - 2 * hSm) / 2 : (h - hBig - hSm) / 2;

        // line 1: "42 Good" (number in category color, gray if stale)
        var num = (s[:aqi] as Number).toString();
        dc.drawText(x, y, fBig, num, Graphics.TEXT_JUSTIFY_LEFT);
        var nw = dc.getTextWidthInPixels(num + " ", fBig);
        dc.setColor(stale ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + nw, y, fBig, fit(dc, s[:catShort] as String, fBig, maxX - x - nw), Graphics.TEXT_JUSTIFY_LEFT);
        y += hBig;

        // line 2: "PM2.5 · Seattle" / "PM2.5 · model estimate" — or, when the data
        // is stale, a "STALE: no phone" badge (the reason matters more then).
        if (three) {
            if (stale) {
                badge(dc, x, y, fSm, hSm, "STALE: " + s[:why], maxX - x);
            } else {
                var p = s[:p] as String;
                var sp = p.find(" ");
                if (sp != null) {
                    p = p.substring(0, sp); // drop Open-Meteo's "9ug"; full view shows it
                }
                var area = s[:area];
                dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
                dc.drawText(x, y, fSm, fit(dc, area != null ? p + " · " + area : p, fSm, maxX - x),
                            Graphics.TEXT_JUSTIFY_LEFT);
            }
            y += hSm;
        }

        // last line: "obs 40m ago" (with a short badge if there was no room above)
        var age = s[:age] as String;
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, fSm, age, Graphics.TEXT_JUSTIFY_LEFT);
        if (stale && !three) {
            var bx = x + dc.getTextWidthInPixels(age + " ", fSm);
            badge(dc, bx, y, fSm, hSm, "STALE: " + s[:why], maxX - bx);
        }
    }

    // Amber pill with black text, trimmed to maxW.
    hidden function badge(dc as Graphics.Dc, bx as Number, y as Number, f as Graphics.FontType,
                          hf as Number, txt as String, maxW as Number) as Void {
        txt = fit(dc, txt, f, maxW - 8);
        var bw = dc.getTextWidthInPixels(txt, f) + 8;
        dc.setColor(0xFFAA00, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(bx, y + 1, bw, hf - 2, 4);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(bx + 4, y, f, txt, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Trim text with "..." until it fits in maxW pixels.
    hidden function fit(dc as Graphics.Dc, t as String, f as Graphics.FontType, maxW as Number) as String {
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
