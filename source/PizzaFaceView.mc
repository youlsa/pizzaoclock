using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.System;
using Toybox.Lang;
using Toybox.Math;
using Toybox.Time;
using Toybox.Time.Gregorian;
using Toybox.ActivityMonitor;
using Toybox.UserProfile;
using Toybox.Application;

const DEFAULT_KCAL_PER_SLICE = 288.0;

// Screenshot switches (sed-replaced by the capture script).
const SHOT_KCAL = -1.0;    // >= 0: pretend this many active kcal were burned today
const SHOT_SLEEP = false;  // true: draw the low-power (always-on) screen

// Radius (as a share of the tip-to-crust distance) that holds 0%, 10%, ... 100% of the
// slice's area, measured on the slice art; drawFilled interpolates between them.
const ARC_R = [0.0, 0.234, 0.364, 0.467, 0.558, 0.637, 0.709, 0.776, 0.838, 0.898, 1.0];

// Colour themes (the "theme" setting): background, time, accent (label and badge), dim text,
// text on the badge. Black-and-white screens always use the first one.
const THEMES = [
    [0x000000, 0xFFFFFF, 0xFFAA00, 0xAAAAAA, 0x000000],   // Classic: black
    [0xFAF3E4, 0x24190F, 0xD9480F, 0x7A6555, 0xFFFFFF],   // Cream: light paper
    [0x1E4D22, 0xFFF8E7, 0xFF5A4E, 0xB9D8B0, 0xFFFFFF],   // Margherita: basil, mozzarella, tomato
];
const SHOT_THEME = -1;     // >= 0: use this theme whatever the setting

// The "Calories per slice" setting, or the default if it is unset or invalid.
function readKcalPerSlice() {
    var v = null;
    try {
        v = Application.Properties.getValue("kcalPerSlice");
    } catch (e) {
        v = null;
    }
    if (v instanceof Lang.String) {
        v = v.toFloat();
    }
    if ((v instanceof Lang.Number || v instanceof Lang.Float) && v >= 10) {
        return v.toFloat();
    }
    return DEFAULT_KCAL_PER_SLICE;
}

// The "Color theme" setting (index into THEMES), 0 if unset, invalid, or a 1-bit screen.
function readTheme() {
    if (WatchUi.loadResource(Rez.Strings.Themes).equals("0")) {
        return 0;
    }
    if (SHOT_THEME >= 0) {
        return SHOT_THEME;
    }
    var v = null;
    try {
        v = Application.Properties.getValue("theme");
    } catch (e) {
        v = null;
    }
    return (v instanceof Lang.Number && v >= 0 && v < THEMES.size()) ? v : 0;
}

// "Slice" watch face: big time, today's pizza slice filling up below it as active calories
// are burned, the number of whole slices in a badge, then kcal / steps / battery.
class PizzaFaceView extends WatchUi.WatchFace {

    hidden var mW = 0;
    hidden var mH = 0;
    hidden var mColor = null;
    hidden var mGhost = null;
    hidden var mKcalPerSlice = DEFAULT_KCAL_PER_SLICE;
    hidden var mSleep = false;
    hidden var mBurnIn = false;
    hidden var mSub = null;   // Instinct-style round subscreen (top right), or null
    hidden var mTimeFont = null;  // the big time font (see art/make_timefont.py), or null
    hidden var mBg = 0x000000;    // colours of the theme in use (see THEMES)
    hidden var mFg = 0xFFFFFF;
    hidden var mAccent = 0xFFAA00;
    hidden var mDim = 0xAAAAAA;
    hidden var mBadgeText = 0x000000;

    function initialize() {
        WatchFace.initialize();
        mKcalPerSlice = readKcalPerSlice();
        applyTheme();
        var s = System.getDeviceSettings();
        mBurnIn = (s has :requiresBurnInProtection) && s.requiresBurnInProtection;
    }

    function onSettingsChanged() {
        mKcalPerSlice = readKcalPerSlice();
        applyTheme();
    }

    hidden function applyTheme() {
        var t = THEMES[readTheme()];
        mBg = t[0];
        mFg = t[1];
        mAccent = t[2];
        mDim = t[3];
        mBadgeText = t[4];
    }

    function onLayout(dc) {
        mW = dc.getWidth();
        mH = dc.getHeight();
        mSub = (WatchUi has :getSubscreen) ? WatchUi.getSubscreen() : null;
        // The largest slice bitmap that is at most ~27% of the screen height.
        var ids = [[Rez.Drawables.slice116, Rez.Drawables.ghost116, 116],
                   [Rez.Drawables.slice90, Rez.Drawables.ghost90, 90],
                   [Rez.Drawables.slice70, Rez.Drawables.ghost70, 70],
                   [Rez.Drawables.slice54, Rez.Drawables.ghost54, 54]];
        var pick = ids[ids.size() - 1];
        for (var i = 0; i < ids.size(); i++) {
            if (ids[i][2] <= mH * 0.27) {
                pick = ids[i];
                break;
            }
        }
        mColor = WatchUi.loadResource(pick[0]);
        mGhost = WatchUi.loadResource(pick[1]);
        mTimeFont = loadTimeFont();
    }

    // Watches with scalable system fonts: their own number typeface at the size in
    // resources-time (about 15% taller than the old system number font).
    (:vecfont)
    hidden function loadTimeFont() {
        if (Graphics has :getVectorFont) {
            return Graphics.getVectorFont({
                :face => WatchUi.loadResource(Rez.Strings.TimeFace),
                :size => WatchUi.loadResource(Rez.Strings.TimeSize).toNumber()});
        }
        return null;
    }

    // Other watches: a bitmap font with only the digits and ':', sized for the watch.
    (:bmfont)
    hidden function loadTimeFont() {
        return WatchUi.loadResource(Rez.Fonts.Time);
    }

    // The big time font if it fits in maxW, else the largest system number font within sysW.
    hidden function timeFont(dc, t, maxW, sysW) {
        if (mTimeFont != null && dc.getTextWidthInPixels(t, mTimeFont) <= maxW) {
            return mTimeFont;
        }
        return fitFont(dc, t, sysW,
            [Graphics.FONT_NUMBER_THAI_HOT, Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM]);
    }

    function onEnterSleep() {
        mSleep = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() {
        mSleep = false;
        WatchUi.requestUpdate();
    }

    // Active calories today: the day's total minus the resting (BMR) share so far, so the
    // slice starts empty every morning. BMR from the user profile (Mifflin-St Jeor).
    hidden function activeKcal() {
        if (SHOT_KCAL >= 0) {
            return SHOT_KCAL;
        }
        var info = ActivityMonitor.getInfo();
        var total = (info has :calories && info.calories != null) ? info.calories : 0;
        var p = UserProfile.getProfile();
        var bmr = 1600.0;
        if (p.weight != null && p.height != null && p.birthYear != null) {
            var age = Gregorian.info(Time.now(), Time.FORMAT_SHORT).year - p.birthYear;
            bmr = 10.0 * p.weight / 1000.0 + 6.25 * p.height - 5.0 * age
                + (p.gender == UserProfile.GENDER_FEMALE ? -161.0 : 5.0);
        }
        var c = System.getClockTime();
        var dayFrac = (c.hour * 3600 + c.min * 60 + c.sec) / 86400.0;
        var active = total - bmr * dayFrac;
        return active > 0 ? active : 0.0;
    }

    hidden function timeString() {
        var c = System.getClockTime();
        var h = c.hour;
        if (!System.getDeviceSettings().is24Hour) {
            h = h % 12;
            if (h == 0) {
                h = 12;
            }
        }
        return h.format("%d") + ":" + c.min.format("%02d");
    }

    hidden function dateString() {
        var d = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        return (d.day_of_week + " " + d.day).toUpper();
    }

    // The largest number font whose text fits in maxW.
    hidden function fitFont(dc, text, maxW, fonts) {
        for (var i = 0; i < fonts.size(); i++) {
            if (dc.getTextWidthInPixels(text, fonts[i]) <= maxW) {
                return fonts[i];
            }
        }
        return fonts[fonts.size() - 1];
    }

    function onUpdate(dc) {
        if ((mSleep || SHOT_SLEEP) && mBurnIn) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            drawLowPower(dc);
            return;
        }
        dc.setColor(mBg, mBg);
        dc.clear();
        var cx = mW / 2;
        var kcal = activeKcal();
        var n = kcal / mKcalPerSlice;

        if (mSub != null) {
            drawWithSubscreen(dc, n);
        } else {
            dc.setColor(mDim, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, mH * 0.15, Graphics.FONT_TINY, dateString(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            var t = timeString();
            dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, mH * 0.31, timeFont(dc, t, mW * 0.78, mW * 0.62), t,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            drawSlice(dc, cx, mH * 0.58, n);
        }

        dc.setColor(mAccent, Graphics.COLOR_TRANSPARENT);
        var label = n.format("%.1f") + ((n >= 0.95 && n < 1.05) ? " slice" : " slices");
        dc.drawText(cx, mH * 0.76, Graphics.FONT_SMALL, label, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var info = ActivityMonitor.getInfo();
        var steps = (info.steps != null) ? info.steps : 0;
        var batt = System.getSystemStats().battery;
        // Use the longest wording that fits the screen width at that height (round bezels).
        var y = mH * 0.86;
        var room = mW * 0.92;
        var shape = System.getDeviceSettings().screenShape;
        if (shape != System.SCREEN_SHAPE_RECTANGLE) {
            var d = y - mH / 2.0;
            var r = mW / 2.0;
            room = (r * r > d * d) ? 2 * Math.sqrt(r * r - d * d) * 0.9 : 0;
        }
        var k = kcal.toNumber() + " kcal";
        var b = batt.toNumber() + "%";
        var lines = [k + "  " + steps + " steps  " + b, k + "  " + steps + "  " + b, k + "  " + b, k];
        var line = lines[lines.size() - 1];
        for (var i = 0; i < lines.size(); i++) {
            if (dc.getTextWidthInPixels(lines[i], Graphics.FONT_XTINY) <= room) {
                line = lines[i];
                break;
            }
        }
        dc.setColor(mDim, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, Graphics.FONT_XTINY, line, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Instinct-style watches: the date goes in the round subscreen at the top right, the slice
    // to its left, and the time big across the middle.
    hidden function drawWithSubscreen(dc, n) {
        var sx = mSub.x + mSub.width / 2.0;
        var sy = mSub.y + mSub.height / 2.0;
        var d = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(sx, sy - mSub.height * 0.2, Graphics.FONT_XTINY, d.day_of_week.toString().toUpper(),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(sx, sy + mSub.height * 0.15, Graphics.FONT_SMALL, d.day.toString(),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var left = mW * 0.12;
        var right = mSub.x - mW * 0.02;
        // keep the slice's badge clear of the subscreen ring and the slice off the top corner
        var sw = mColor.getWidth();
        var cx = (left + right) / 2;
        var maxCx = mSub.x - sw * 0.42 - mW * 0.12;
        if (cx > maxCx) {
            cx = maxCx;
        }
        drawSlice(dc, cx, sy + mSub.height * 0.12, n);
        var t = timeString();
        dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(mW / 2, mH * 0.565, timeFont(dc, t, mW * 0.94, mW * 0.84), t,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // The current slice fills from the tip to the crust; whole slices go in a badge.
    hidden function drawSlice(dc, cx, cy, n) {
        var whole = n.toNumber();
        var frac = n - whole;
        var sw = mColor.getWidth();
        var sh = mColor.getHeight();
        var x = (cx - sw / 2).toNumber();
        var y = (cy - sh / 2).toNumber();
        dc.drawBitmap(x, y, mGhost);
        if (frac > 0) {
            drawFilled(dc, x, y, sw, sh, frac);
        }
        if (whole > 0) {
            var s = whole.toString();
            var font = Graphics.FONT_XTINY;
            var dims = dc.getTextDimensions(s, font) as Lang.Array<Lang.Number>;
            var r = (dims[1] * 0.55 > dims[0] * 0.5 + 3) ? dims[1] * 0.55 : dims[0] * 0.5 + 3;
            var bx = x + sw * 0.92;
            var by = y + sh * 0.12;
            dc.setColor(mBg, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(bx, by, r + 2);
            dc.setColor(mAccent, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(bx, by, r);
            dc.setColor(mBadgeText, Graphics.COLOR_TRANSPARENT);
            dc.drawText(bx, by, font, s, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Colours the part of the slice within a circle around its tip (bottom left), as if the
    // pizza were eaten from the middle of the pie outwards; the edge is a round arc. The radius
    // comes from ARC_R so that the coloured area matches the fraction earned.
    hidden function drawFilled(dc, x, y, sw, sh, frac) {
        var t = frac * 10.0;
        var i = t.toNumber();
        if (i > 9) {
            i = 9;
        }
        var r = 0.97 * sw * (ARC_R[i] + (ARC_R[i + 1] - ARC_R[i]) * (t - i));
        var tx = x + 0.03 * sw;
        var ty = y + 0.95 * sh;
        // one clipped copy of the bitmap per strip of rows, each strip as wide as the circle there
        var step = (sh >= 90) ? 2 : 1;
        for (var row = 0; row < sh; row += step) {
            var dy = ty - (y + row + step / 2.0);
            var q = r * r - dy * dy;
            if (q <= 0) {
                continue;
            }
            var cw = (tx + Math.sqrt(q) - x + 0.5).toNumber();
            if (cw > 0) {
                dc.setClip(x, y + row, cw, step);
                dc.drawBitmap(x, y, mColor);
            }
        }
        dc.clearClip();
    }

    // Always-on screen on AMOLED watches: only the time, dim grey, moved a little every minute
    // so no pixel stays lit (burn-in protection keeps under ~10% of pixels on).
    hidden function drawLowPower(dc) {
        var t = timeString();
        var m = System.getClockTime().min;
        var dx = ((m % 5) - 2) * mW * 0.02;
        var dy = (((m / 5) % 5) - 2) * mH * 0.02;
        dc.setColor(0x555555, Graphics.COLOR_TRANSPARENT);
        dc.drawText(mW / 2 + dx, mH * 0.42 + dy, fitFont(dc, t, mW * 0.45,
            [Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD, Graphics.FONT_LARGE]),
            t, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
