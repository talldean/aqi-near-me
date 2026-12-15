import Toybox.Application;
import Toybox.Lang;
import Toybox.Notifications;
import Toybox.System;
import Toybox.WatchUi;

// The app class is loaded in all three contexts (background, glance, widget),
// so it is annotated :background. It only touches foreground-only classes
// from methods the background never calls.
(:background)
class AqiApp extends Application.AppBase {

    // Opened from one of our alerts: start on the second page, which has the
    // colors and advice Garmin's alert screen can't show.
    hidden var _fromAlert as Boolean = false;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
        _fromAlert = state != null && state[:launchedFromNotification] != null;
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
        // Two pages: the reading, then today and tomorrow (DOWN or swipe up)
        if (Toybox has :Notifications) {
            // an alert opened while the app is already running
            Notifications.registerForNotificationMessages(method(:onAlertMessage));
        }
        var loop = new WatchUi.ViewLoop(new AqiPages(), {:wrap => false, :page => _fromAlert ? 1 : 0});
        return [loop, new WatchUi.ViewLoopDelegate(loop)];
    }

    (:typecheck(disableBackgroundCheck))
    function onAlertMessage(m as Notifications.NotificationMessage) as Void {
        if (m.type == Notifications.NOTIFICATION_MESSAGE_TYPE_SELECTED) {
            var loop = new WatchUi.ViewLoop(new AqiPages(), {:wrap => false, :page => 1});
            WatchUi.switchToView(loop, new WatchUi.ViewLoopDelegate(loop), WatchUi.SLIDE_IMMEDIATE);
        }
    }

    function onSettingsChanged() as Void {
        Sched.refreshSoon();
        WatchUi.requestUpdate();
    }
}
