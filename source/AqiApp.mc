import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// The app class is loaded in all three contexts (background, glance, widget),
// so it is annotated :background. It only touches foreground-only classes
// from methods the background never calls.
(:background)
class AqiApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new AqiServiceDelegate()];
    }

    // Delivered in the foreground (glance or widget) after Background.exit().
    // The foreground is the only place that writes Storage.
    (:glance)
    function onBackgroundData(data as Application.PersistableType) as Void {
        Store.saveResult(data);
        Sched.ensureHourly();
        WatchUi.requestUpdate();
    }

    (:glance)
    function getGlanceView() as [WatchUi.GlanceView] or [WatchUi.GlanceView, WatchUi.GlanceViewDelegate] or Null {
        Sched.onOpen();
        Comp.publish(null);
        return [new AqiGlanceView()];
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        Sched.onOpen();
        Comp.publish(null);
        return [new AqiWidgetView(), new AqiWidgetDelegate()];
    }

    function onSettingsChanged() as Void {
        Sched.refreshSoon();
        WatchUi.requestUpdate();
    }
}
