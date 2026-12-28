import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services
import "../../components/Icons.js" as Icons
import "../../components/Hijri.js" as Hijri

PopoutPanel {
    id: root

    panelWidth: 360
    property int tab: 0 // 0 = Gregorian (default), 1 = Hijri

    property int gregYear: 2026
    property int gregMonth: 1
    property int hijriYear: 1448
    property int hijriMonth: 1

    readonly property date today: sysClock.date
    readonly property int todayY: today.getFullYear()
    readonly property int todayM: today.getMonth() + 1
    readonly property int todayD: today.getDate()
    readonly property int todayJdn: Hijri.gregorianToJdn(todayY, todayM, todayD)
    readonly property string localeName: Qt.locale().name
    readonly property string langCode: localeName.split("_")[0].toLowerCase()
    readonly property int firstDayOfWeek: Qt.locale().firstDayOfWeek // 0 = Sunday .. 6 = Saturday
    readonly property bool smoothMotion: Config.animations.enabled && !Config.animations.reduced_motion

    readonly property string timeText: {
        const h = today.getHours(), m = today.getMinutes(), s = today.getSeconds();
        const mm = (m < 10 ? "0" : "") + m;
        const ss = (s < 10 ? "0" : "") + s;
        if (Config.clock.hour_12) {
            const h12 = (h % 12) === 0 ? 12 : (h % 12);
            return h12 + ":" + mm + (Config.clock.show_seconds ? ":" + ss : "");
        }
        return (h < 10 ? "0" : "") + h + ":" + mm + (Config.clock.show_seconds ? ":" + ss : "");
    }
    readonly property string ampm: today.getHours() < 12 ? "AM" : "PM"

    readonly property string longDate: {
        const loc = Qt.locale();
        const wd = loc.dayName(today.getDay(), Locale.LongFormat);
        const mon = loc.standaloneMonthName(today.getMonth(), Locale.LongFormat);
        return wd + ", " + todayD + " " + mon + " " + todayY;
    }
    readonly property string todayHijriText: Hijri.format(new Date(), Config.clock.hijri_day_adjustment, langCode)

    readonly property var gregCells: buildGregCells(gregYear, gregMonth)
    readonly property var hijriCells: buildHijriCells(hijriYear, hijriMonth)

    readonly property string monthTitle: {
        if (tab === 0) {
            return Qt.locale().standaloneMonthName(gregMonth - 1, Locale.LongFormat) + " " + gregYear;
        }
        return Hijri.monthName(hijriMonth, langCode) + " " + hijriYear + " " + Hijri.yearSuffix(langCode);
    }

    readonly property bool canPrev: tab === 0 ? true : !(hijriYear <= Hijri.START_YEAR && hijriMonth <= 1)
    readonly property bool canNext: tab === 0 ? true : !(hijriYear >= Hijri.END_YEAR && hijriMonth >= 12)

    function pad2(n: int): string { return (n < 10 ? "0" : "") + n; }

    // Monday-first weekday index used by Hijri.js -> JS day index (0 = Sunday).
    function monday0ToJsDay(m0: int): int { return (m0 + 1) % 7; }

    function buildGregCells(year: int, month: int): var {
        const cells = [];
        const firstJs = new Date(year, month - 1, 1).getDay();
        const offset = (firstJs - root.firstDayOfWeek + 7) % 7;
        const days = new Date(year, month, 0).getDate();
        for (let i = 0; i < offset; i++) cells.push({ day: 0, today: false });
        for (let d = 1; d <= days; d++) {
            cells.push({
                day: d,
                today: year === root.todayY && month === root.todayM && d === root.todayD,
            });
        }
        while (cells.length % 7 !== 0) cells.push({ day: 0, today: false });
        return cells;
    }

    function buildHijriCells(year: int, month: int): var {
        const cells = [];
        const info = Hijri.monthInfo(year, month);
        if (!info) return cells;
        const cur = Hijri.fromJdn(root.todayJdn + Config.clock.hijri_day_adjustment);
        const firstJs = monday0ToJsDay(info.firstWeekday);
        const offset = (firstJs - root.firstDayOfWeek + 7) % 7;
        for (let i = 0; i < offset; i++) cells.push({ day: 0, today: false });
        for (let d = 1; d <= info.length; d++) {
            cells.push({
                day: d,
                today: cur !== null && cur.year === year && cur.month === month && cur.day === d,
            });
        }
        while (cells.length % 7 !== 0) cells.push({ day: 0, today: false });
        return cells;
    }

    function prevMonth(): void {
        if (!root.canPrev) return;
        if (root.tab === 0) {
            if (root.gregMonth === 1) { root.gregMonth = 12; root.gregYear -= 1; }
            else root.gregMonth -= 1;
        } else {
            const p = Hijri.addMonths(root.hijriYear, root.hijriMonth, -1);
            root.hijriYear = p.year;
            root.hijriMonth = p.month;
        }
    }

    function nextMonth(): void {
        if (!root.canNext) return;
        if (root.tab === 0) {
            if (root.gregMonth === 12) { root.gregMonth = 1; root.gregYear += 1; }
            else root.gregMonth += 1;
        } else {
            const p = Hijri.addMonths(root.hijriYear, root.hijriMonth, 1);
            root.hijriYear = p.year;
            root.hijriMonth = p.month;
        }
    }

    function goToday(): void {
        if (root.tab === 0) {
            root.gregYear = root.todayY;
            root.gregMonth = root.todayM;
        } else {
            const h = Hijri.fromJdn(root.todayJdn + Config.clock.hijri_day_adjustment);
            if (h) { root.hijriYear = h.year; root.hijriMonth = h.month; }
        }
    }

    function css(c: color, alpha: real): string {
        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")";
    }

    function paintClock(): void {
        const ctx = face.getContext("2d");
        ctx.reset();
        const w = face.width, h = face.height;
        const cx = w / 2, cy = h / 2;
        const r = Math.min(w, h) / 2 - 2.5;
        const tau = Math.PI * 2;

        // Face
        ctx.beginPath();
        ctx.arc(cx, cy, r, 0, tau);
        ctx.fillStyle = css(Colors.foreground, 0.035);
        ctx.fill();
        ctx.lineWidth = 1.5;
        ctx.strokeStyle = css(Colors.accent, 0.35);
        ctx.stroke();

        // Tick marks
        for (let i = 0; i < 60; i++) {
            const major = i % 5 === 0;
            const a = (i / 60) * tau - Math.PI / 2;
            const r1 = r - (major ? 11 : 5.5);
            const r2 = r - 4;
            ctx.beginPath();
            ctx.moveTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1);
            ctx.lineTo(cx + Math.cos(a) * r2, cy + Math.sin(a) * r2);
            ctx.lineWidth = major ? 2 : 1;
            ctx.strokeStyle = major ? css(Colors.foreground, 0.62) : css(Colors.foreground, 0.22);
            ctx.stroke();
        }

        // Quarter numerals
        ctx.font = "600 9.5px 'Noto Sans'";
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        ctx.fillStyle = css(Colors.foreground, 0.55);
        const numR = r - 21;
        const numerals = [[12, -Math.PI / 2], [3, 0], [6, Math.PI / 2], [9, Math.PI]];
        for (let i = 0; i < numerals.length; i++) {
            const a = numerals[i][1];
            ctx.fillText(String(numerals[i][0]), cx + Math.cos(a) * numR, cy + Math.sin(a) * numR);
        }

        // Hands
        const now = new Date();
        const ms = root.smoothMotion ? now.getMilliseconds() : 0;
        const sec = now.getSeconds() + ms / 1000;
        const min = now.getMinutes() + sec / 60;
        const hr = (now.getHours() % 12) + min / 60;

        function hand(angle, len, width, color, tail) {
            const a = angle - Math.PI / 2;
            ctx.beginPath();
            ctx.lineCap = "round";
            ctx.lineWidth = width;
            ctx.strokeStyle = color;
            ctx.moveTo(cx - Math.cos(a) * (tail || 0), cy - Math.sin(a) * (tail || 0));
            ctx.lineTo(cx + Math.cos(a) * len, cy + Math.sin(a) * len);
            ctx.stroke();
        }

        hand((hr / 12) * tau, r * 0.48, 4.2, css(Colors.foreground, 0.95), 0);
        hand((min / 60) * tau, r * 0.70, 2.8, css(Colors.foreground, 0.95), 0);
        hand((sec / 60) * tau, r * 0.80, 1.6, css(Colors.accent, 1.0), r * 0.16);

        // Center pin
        ctx.beginPath();
        ctx.arc(cx, cy, 3.6, 0, tau);
        ctx.fillStyle = css(Colors.accent, 1.0);
        ctx.fill();
        ctx.beginPath();
        ctx.arc(cx, cy, 1.4, 0, tau);
        ctx.fillStyle = css(Colors.background, 1.0);
        ctx.fill();
    }

    SystemClock {
        id: sysClock
        precision: SystemClock.Seconds
    }

    Component.onCompleted: {
        const d = new Date();
        root.gregYear = d.getFullYear();
        root.gregMonth = d.getMonth() + 1;
        const h = Hijri.fromDate(d, Config.clock.hijri_day_adjustment);
        if (h) {
            root.hijriYear = h.year;
            root.hijriMonth = h.month;
        }
        face.requestPaint();
    }

    // Redraw the analog clock smoothly (50 ms) while visible; with reduced
    // motion it only redraws once per second / on palette changes.
    Timer {
        interval: 50
        repeat: true
        running: root.visible && root.smoothMotion
        onTriggered: face.requestPaint()
    }
    Connections {
        target: sysClock
        function onDateChanged(): void {
            if (!root.smoothMotion) face.requestPaint();
        }
    }
    Connections {
        target: Colors
        function onAccentChanged(): void { face.requestPaint(); }
        function onForegroundChanged(): void { face.requestPaint(); }
        function onBackgroundChanged(): void { face.requestPaint(); }
    }

    // ---- header: analog clock + digital time -------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        Canvas {
            id: face
            Layout.preferredWidth: 118
            Layout.preferredHeight: 118
            Layout.alignment: Qt.AlignVCenter
            antialiasing: true
            onPaint: root.paintClock()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            RowLayout {
                spacing: 6
                StyledText {
                    text: root.timeText
                    strong: true
                    font.pixelSize: 30
                    font.weight: Font.DemiBold
                    color: Colors.foreground
                }
                StyledText {
                    visible: Config.clock.hour_12
                    text: root.ampm
                    muted: true
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    Layout.alignment: Qt.AlignBottom
                    Layout.bottomMargin: 6
                }
            }

            StyledText {
                text: root.longDate
                muted: true
                font.pixelSize: 12
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            StyledText {
                visible: Config.clock.hijri_enabled
                text: root.todayHijriText
                color: Colors.accent
                font.pixelSize: 12
                font.weight: Font.DemiBold
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }
    }

    // ---- Gregorian / Hijri tabs -------------------------------------------
    Rectangle {
        visible: Config.clock.hijri_enabled
        Layout.fillWidth: true
        Layout.preferredHeight: visible ? 34 : 0
        radius: 11
        color: Colors.withAlpha(Colors.foreground, 0.06)

        Rectangle {
            width: (parent.width - 6) / 2
            height: parent.height - 6
            y: 3
            x: 3 + root.tab * ((parent.width - 6) / 2)
            radius: 8
            color: Colors.withAlpha(Colors.accent, 0.2)
            border.width: 1
            border.color: Colors.withAlpha(Colors.accent, 0.4)
            Behavior on x { NumberAnimation { duration: Config.reducedMotion ? 0 : Math.max(100, Config.animMs * 0.9); easing.type: Easing.OutCubic } }
        }

        Row {
            anchors.fill: parent
            spacing: 0

            Repeater {
                model: ["Gregorian", "Hijri"]

                delegate: Item {
                    required property string modelData
                    required property int index
                    width: (parent.width) / 2
                    height: parent.height

                    StyledText {
                        anchors.centerIn: parent
                        text: parent.modelData
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: root.tab === parent.index ? Colors.accent : Colors.muted
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.tab = parent.index
                    }
                }
            }
        }
    }

    // ---- month navigation ---------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Item {
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30

            Rectangle {
                anchors.fill: parent
                radius: 9
                color: Colors.withAlpha(Colors.foreground, prevMouse.containsMouse && root.canPrev ? 0.1 : 0)
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            Icon {
                anchors.centerIn: parent
                text: Icons.chevronLeft
                size: 17
                tone: Colors.foreground
                opacity: root.canPrev ? 1.0 : 0.3
            }
            MouseArea {
                id: prevMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.canPrev
                cursorShape: Qt.PointingHandCursor
                onClicked: root.prevMonth()
            }
        }

        StyledText {
            text: root.monthTitle
            strong: true
            font.pixelSize: 14
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
        }

        Item {
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30

            Rectangle {
                anchors.fill: parent
                radius: 9
                color: Colors.withAlpha(Colors.foreground, nextMouse.containsMouse && root.canNext ? 0.1 : 0)
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            Icon {
                anchors.centerIn: parent
                text: Icons.chevronRight
                size: 17
                tone: Colors.foreground
                opacity: root.canNext ? 1.0 : 0.3
            }
            MouseArea {
                id: nextMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.canNext
                cursorShape: Qt.PointingHandCursor
                onClicked: root.nextMonth()
            }
        }

        PanelButton {
            small: true
            tone: "ghost"
            label: "Today"
            onClicked: root.goToday()
        }
    }

    // ---- weekday header ------------------------------------------------------
    Row {
        Layout.fillWidth: true
        readonly property real colW: width / 7

        Repeater {
            model: 7

            delegate: Item {
                required property int index
                width: parent.colW
                height: 22

                StyledText {
                    anchors.centerIn: parent
                    text: Qt.locale().standaloneDayName((root.firstDayOfWeek + parent.index) % 7, Locale.ShortFormat)
                    muted: true
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
            }
        }
    }

    // ---- day grid -------------------------------------------------------------
    Grid {
        id: dayGrid
        Layout.fillWidth: true
        columns: 7
        readonly property var cells: root.tab === 0 ? root.gregCells : root.hijriCells

        Repeater {
            model: dayGrid.cells

            delegate: Item {
                id: dayCell
                required property var modelData
                width: dayGrid.width / 7
                height: 34

                Rectangle {
                    visible: dayCell.modelData.day > 0
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    radius: 14
                    color: dayCell.modelData.today ? Colors.accent : "transparent"
                    border.width: 0

                    Behavior on color { ColorAnimation { duration: Config.animMs } }

                    StyledText {
                        anchors.centerIn: parent
                        text: dayCell.modelData.day > 0 ? String(dayCell.modelData.day) : ""
                        color: dayCell.modelData.today ? Colors.accentForeground : Colors.foreground
                        font.pixelSize: 12
                        font.weight: dayCell.modelData.today ? Font.Bold : Font.Normal
                    }
                }
            }
        }
    }

    StyledText {
        visible: root.tab === 1
        Layout.fillWidth: true
        text: "Umm al-Qura calendar (ICU data)"
            + (Config.clock.hijri_day_adjustment !== 0
                ? (" · adjusted by " + (Config.clock.hijri_day_adjustment > 0 ? "+" : "") + Config.clock.hijri_day_adjustment + " day" + (Math.abs(Config.clock.hijri_day_adjustment) === 1 ? "" : "s"))
                : "")
        muted: true
        font.pixelSize: 10
        horizontalAlignment: Text.AlignHCenter
    }

    StyledText {
        visible: root.tab === 0 && Config.clock.hijri_enabled
        Layout.fillWidth: true
        text: "Hijri dates use the Umm al-Qura calendar"
            + (Config.clock.hijri_day_adjustment !== 0
                ? (" · adjustment " + (Config.clock.hijri_day_adjustment > 0 ? "+" : "") + Config.clock.hijri_day_adjustment + " day" + (Math.abs(Config.clock.hijri_day_adjustment) === 1 ? "" : "s"))
                : "")
        muted: true
        font.pixelSize: 10
        horizontalAlignment: Text.AlignHCenter
    }
}
