import Toybox.Graphics;
import Toybox.Lang;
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

        // category-colored arc across the top of the bezel
        dc.setPenWidth(h / 30);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, h / 2, w / 2 - h / 40, Graphics.ARC_COUNTER_CLOCKWISE, 30, 150);
        dc.setPenWidth(1);

        // area / "model estimate"
        var area = s[:area];
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 20 / 100, Graphics.FONT_XTINY, area != null ? area : "", ctr);

        // big number
        dc.setColor(stale ? 0x7A7A7A : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 41 / 100, Graphics.FONT_NUMBER_HOT, (s[:aqi] as Number).toString(), ctr);

        // category, pollutant
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 60 / 100, Graphics.FONT_SMALL, s[:cat] as String, ctr);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 70 / 100, Graphics.FONT_XTINY, "US AQI · " + s[:p], ctr);

        // "obs 40m ago"
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 78 / 100, Graphics.FONT_XTINY, s[:age] as String, ctr);

        // stale badge with reason
        if (stale) {
            var txt = "STALE: " + s[:why];
            var f = Graphics.FONT_XTINY;
            var bw = dc.getTextWidthInPixels(txt, f) + 16;
            var bh = dc.getFontHeight(f);
            var by = h * 87 / 100;
            dc.setColor(0xFFAA00, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(cx - bw / 2, by - bh / 2, bw, bh, bh / 2);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, by, f, txt, ctr);
        }
    }
}

// Select / tap: ask for a refresh as soon as the 5-minute rule allows.
class AqiWidgetDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onSelect() as Boolean {
        Sched.refreshSoon();
        return true;
    }
}
