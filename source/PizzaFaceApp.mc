using Toybox.Application;
using Toybox.WatchUi;

class PizzaFaceApp extends Application.AppBase {

    hidden var mView = null;

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        mView = new PizzaFaceView();
        return [mView];
    }

    // Settings were changed in Garmin Connect while the watch face is running.
    function onSettingsChanged() {
        if (mView != null) {
            mView.onSettingsChanged();
        }
        WatchUi.requestUpdate();
    }
}
