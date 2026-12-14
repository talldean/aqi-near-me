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
        dc.drawText(x + nw, y, fBig, (s[:catShort] as String) + " · " + s[:p], Graphics.TEXT_JUSTIFY_LEFT);
        y += hBig;

        // line 2: area (or "model estimate") — or the stale badge if short on room
        var area = s[:area];
        if (three) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, fSm, area != null ? area : "", Graphics.TEXT_JUSTIFY_LEFT);
            y += hSm;
        }

        // last line: "obs 40m ago", plus "STALE: reason" badge
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        var age = s[:age] as String;
        dc.drawText(x, y, fSm, age, Graphics.TEXT_JUSTIFY_LEFT);
        if (stale) {
            var bx = x + dc.getTextWidthInPixels(age + "  ", fSm);
            var txt = "STALE " + s[:why];
            var bw = dc.getTextWidthInPixels(txt, fSm) + 8;
            if (bx + bw > w) {
                txt = "STALE";
                bw = dc.getTextWidthInPixels(txt, fSm) + 8;
            }
            dc.setColor(0xFFAA00, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(bx, y + 1, bw, hSm - 2, 4);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.drawText(bx + 4, y, fSm, txt, Graphics.TEXT_JUSTIFY_LEFT);
        }
    }
}
