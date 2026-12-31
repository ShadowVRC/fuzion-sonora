/*
 * ArcOS Sonora Control Center (org.arcos.controlcenter)
 * - Single 3-slider Control Center icon on the dock (matches reference sheet)
 * - Expandable in-menu sub-views with back button:
 *     Wi-Fi: on/off toggle + available networks list
 *     Bluetooth: on/off toggle + available/paired devices list
 *     Sound Output: opened via gear icon on Volume row; speakers/sinks only (no mics)
 * - Performance: polls hardware status only while open
 * - Opens custom ArcOS Settings (/usr/local/bin/arcos-settings)
 */
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.notificationmanager as NotificationManager
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property color accent: "#F28A7B"
    readonly property color accentHover: "#D96F64"
    readonly property bool isDark: Kirigami.Theme.backgroundColor.r < 0.5
    readonly property color glassBg: isDark ? Qt.rgba(0.10, 0.12, 0.17, 0.90) : Qt.rgba(0.95, 0.95, 0.94, 0.92)
    readonly property color tileBg: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color tileHover: isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color borderCol: isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color fgPrimary: isDark ? "#F4F2F1" : "#25242A"
    readonly property color fgMuted: isDark ? "#B5B3BE" : "#6F6D75"

    // "main" | "wifi" | "bluetooth" | "sound"
    property string activeView: "main"

    property bool wifiOn: false
    property string wifiName: "Off"
    property bool btOn: false
    property string btName: "Off"
    property bool nightLightOn: false
    property int volumePct: 70
    property int brightnessPct: 80
    property string mediaTitle: "Nothing playing"
    property bool mediaPlaying: false

    // Sub-view lists
    property bool wifiAvailable: false
    property bool btAvailable: false
    property bool brightnessAvailable: false
    property string listMessage: ""
    property var wifiList: []
    property var btList: []
    property string btBusy: ""          // "scan", "power" or the address being connected
    function btRun(busy, ...args) {
        if (btBusy !== "") return;      // one Bluetooth action at a time
        btBusy = busy;
        listMessage = "";
        cc(...args);
    }
    property var sinkList: []
    property string pendingWifiSsid: ""

    NotificationManager.Settings {
        id: notifSettings
    }

    readonly property bool dndOn: {
        const until = notifSettings.notificationsInhibitedUntil;
        return until !== undefined && !isNaN(until.getTime()) && until.getTime() > Date.now();
    }

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            const out = (data["stdout"] || "").trim();
            if (sourceName.indexOf("arcos-cc") < 0 || out.length === 0) return;
            try {
                root.applyReply(JSON.parse(out));
            } catch (e) {
                console.warn("arcos-cc:", e, data["stderr"]);
            }
        }
    }

    function applyReply(d) {
        if (d.kind === "status") {
            root.wifiAvailable = d.wifiAvailable;
            root.wifiOn = d.wifiOn;
            root.wifiName = d.wifiName || "Not connected";
            root.btAvailable = d.btAvailable;
            if (root.btBusy === "") root.btOn = d.btOn;
            root.btName = d.btName || "On";
            root.nightLightOn = d.nightLight;
            root.brightnessAvailable = d.brightness >= 0;
            if (!root.isDraggingSlider) {
                if (d.volume >= 0) root.volumePct = d.muted ? 0 : d.volume;
                if (d.brightness >= 0) root.brightnessPct = d.brightness;
            }
            root.mediaTitle = d.mediaTitle || "Nothing playing";
            root.mediaPlaying = d.mediaPlaying;
            return;
        }
        root.listMessage = d.message || "";
        if (d.kind === "wifi") root.wifiList = d.rows;
        else if (d.kind === "bt") { root.btList = d.rows; root.btOn = d.on; root.btBusy = ""; }
        else if (d.kind === "sinks") root.sinkList = d.rows;
    }

    function shellQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function runCmd(cmd) {
        exec.connectSource(cmd);
    }

    function cc(...args) {
        runCmd("/usr/local/bin/arcos-cc " + args.map(shellQuote).join(" "));
    }

    // Apps are started detached, so the button still works while the app is open
    function launch(cmd) {
        root.expanded = false;
        runCmd("setsid -f " + cmd + " >/dev/null 2>&1");
    }

    function refreshStatus() { cc("status"); }
    function loadWifiList() { cc("wifi"); }
    function loadBtList() { cc("bt"); }
    function loadSinkList() { cc("sinks"); }

    function openSubView(viewName) {
        root.activeView = viewName;
        root.pendingWifiSsid = "";
        root.listMessage = "";
        if (viewName === "wifi") loadWifiList();
        else if (viewName === "bluetooth") loadBtList();
        else if (viewName === "sound") loadSinkList();
    }

    function toggleDnd() {
        if (root.dndOn) {
            notifSettings.notificationsInhibitedUntil = new Date(0);
        } else {
            const d = new Date();
            d.setFullYear(d.getFullYear() + 1);
            notifSettings.notificationsInhibitedUntil = d;
        }
        notifSettings.save();
    }

    onExpandedChanged: {
        if (expanded) {
            root.activeView = "main";
            root.pendingWifiSsid = "";
            refreshStatus();
        }
    }

    // Performance: only poll while the popup is open and user is not dragging a slider
    Timer {
        interval: 4000
        running: root.expanded
        repeat: true
        onTriggered: {
            if (root.activeView === "main" && !root.isDraggingSlider) root.refreshStatus();
        }
    }
    property bool isDraggingSlider: false

    preferredRepresentation: compactRepresentation

    // SINGLE Control Center icon (3 horizontal toggle sliders matching reference sheet)
    compactRepresentation: Item {
        id: ccCompact
        implicitWidth: 40
        implicitHeight: 40
        Layout.preferredWidth: 40
        Layout.minimumWidth: 40
        Layout.maximumWidth: 40
        Layout.preferredHeight: 40
        Layout.alignment: Qt.AlignVCenter

        Rectangle {
            anchors.centerIn: parent
            width: 36
            height: 36
            radius: 11
            color: ccHover.hovered ? root.tileHover : "transparent"
            Behavior on color { ColorAnimation { duration: 100 } }
        }

        // Crisp 3-row horizontal sliders glyph (immune to squircle icon overrides)
        Item {
            anchors.centerIn: parent
            width: 20
            height: 16

            // Row 1
            Rectangle { y: 1; width: 20; height: 2.2; radius: 1.1; color: root.fgPrimary }
            Rectangle { x: 4; y: -1; width: 6; height: 6; radius: 3; color: root.fgPrimary }
            // Row 2
            Rectangle { y: 7; width: 20; height: 2.2; radius: 1.1; color: root.fgPrimary }
            Rectangle { x: 11; y: 5; width: 6; height: 6; radius: 3; color: root.fgPrimary }
            // Row 3
            Rectangle { y: 13; width: 20; height: 2.2; radius: 1.1; color: root.fgPrimary }
            Rectangle { x: 6; y: 11; width: 6; height: 6; radius: 3; color: root.fgPrimary }
        }

        HoverHandler { id: ccHover }
        TapHandler { onTapped: root.expanded = !root.expanded }
    }

    // Floating Control Center popup card with expandable sub-views
    fullRepresentation: Item {
        Layout.preferredWidth: 360
        Layout.preferredHeight: 420
        Layout.minimumWidth: 340
        Layout.minimumHeight: 400

        Rectangle {
            anchors.fill: parent
            radius: 22
            color: root.glassBg
            border.color: root.borderCol
            border.width: 1
            clip: true

            // ---------------- MAIN VIEW ----------------
            ColumnLayout {
                visible: root.activeView === "main"
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                // Header row: "Devices" + Settings & Power
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Devices"
                        color: root.fgPrimary
                        font.family: "Inter"
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }

                    // Settings button (opens custom ArcOS Settings)
                    Rectangle {
                        width: 30; height: 30; radius: 15
                        color: setHover.hovered ? root.tileHover : root.tileBg
                        Text { anchors.centerIn: parent; text: "⚙"; color: root.fgPrimary; font.pixelSize: 15 }
                        HoverHandler { id: setHover }
                        TapHandler {
                            onTapped: {
                                root.launch("/usr/local/bin/arcos-settings");
                            }
                        }
                    }

                    // Power button
                    Rectangle {
                        width: 30; height: 30; radius: 15
                        color: pwrHover.hovered ? root.tileHover : root.tileBg
                        Text { anchors.centerIn: parent; text: "⏻"; color: root.fgPrimary; font.pixelSize: 14 }
                        HoverHandler { id: pwrHover }
                        TapHandler {
                            onTapped: {
                                root.expanded = false;
                                root.runCmd("busctl --user call org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt promptAll");
                            }
                        }
                    }
                }

                // Connectivity pills: Wi-Fi & Bluetooth (click to expand sub-view)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    // Wi-Fi pill
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62
                        radius: 16
                        color: root.wifiOn ? root.accent : (wHover.hovered ? root.tileHover : root.tileBg)
                        Behavior on color { ColorAnimation { duration: 130 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            spacing: 10

                            Text {
                                text: "ᯤ"
                                color: root.wifiOn ? "#171A27" : root.fgPrimary
                                font.pixelSize: 18
                                font.weight: Font.Bold
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: "Wi-Fi"
                                    color: root.wifiOn ? "#171A27" : root.fgPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: !root.wifiAvailable ? "No adapter" : root.wifiOn ? root.wifiName : "Off"
                                    color: root.wifiOn ? Qt.rgba(0.09, 0.1, 0.15, 0.78) : root.fgMuted
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                }
                            }

                            Text {
                                text: "›"
                                color: root.wifiOn ? "#171A27" : root.fgMuted
                                font.pixelSize: 18
                            }
                        }

                        HoverHandler { id: wHover }
                        TapHandler { onTapped: root.openSubView("wifi") }
                    }

                    // Bluetooth pill
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62
                        radius: 16
                        color: root.btOn ? root.accent : (bHover.hovered ? root.tileHover : root.tileBg)
                        Behavior on color { ColorAnimation { duration: 130 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            spacing: 10

                            Text {
                                text: "ᛒ"
                                color: root.btOn ? "#171A27" : root.fgPrimary
                                font.pixelSize: 19
                                font.weight: Font.Bold
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: "Bluetooth"
                                    color: root.btOn ? "#171A27" : root.fgPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: !root.btAvailable ? "No adapter" : root.btOn ? root.btName : "Off"
                                    color: root.btOn ? Qt.rgba(0.09, 0.1, 0.15, 0.78) : root.fgMuted
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                }
                            }

                            Text {
                                text: "›"
                                color: root.btOn ? "#171A27" : root.fgMuted
                                font.pixelSize: 18
                            }
                        }

                        HoverHandler { id: bHover }
                        TapHandler { onTapped: root.openSubView("bluetooth") }
                    }
                }

                // Four square quick tiles (clean monochrome glyphs, never app squircles)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Repeater {
                        model: [
                            { id: "night", glyph: "☾", label: "Night Light", active: root.nightLightOn },
                            { id: "dnd", glyph: "⊘", label: "Do Not\nDisturb", active: root.dndOn },
                            { id: "theme", glyph: root.isDark ? "☀" : "◐", label: root.isDark ? "Light" : "Dark", active: false },
                            { id: "shot", glyph: "◩", label: "Screenshot", active: false }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 74
                            radius: 16
                            color: modelData.active ? root.accent : (qHover.hovered ? root.tileHover : root.tileBg)
                            Behavior on color { ColorAnimation { duration: 120 } }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 5
                                width: parent.width - 6

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: parent.parent.modelData.glyph
                                    color: parent.parent.modelData.active ? "#171A27" : root.fgPrimary
                                    font.pixelSize: 19
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: parent.parent.modelData.label
                                    color: parent.parent.modelData.active ? "#171A27" : root.fgPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                    lineHeight: 1.05
                                }
                            }

                            HoverHandler { id: qHover }
                            TapHandler {
                                onTapped: {
                                    const id = parent.modelData.id;
                                    if (id === "night") {
                                        root.nightLightOn = !root.nightLightOn;
                                        root.cc("night", root.nightLightOn ? "on" : "off");
                                    } else if (id === "dnd") {
                                        root.toggleDnd();
                                    } else if (id === "theme") {
                                        root.runCmd("/usr/local/bin/arcos-theme toggle");
                                    } else if (id === "shot") {
                                        root.launch("spectacle");
                                    }
                                }
                            }
                        }
                    }
                }

                // Volume slider with Settings/Expand button at its right end
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "Volume"
                        color: root.fgPrimary
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        // Crisp vector speaker icon (replaces emoji)
                        Item {
                            width: 18
                            height: 18
                            // Speaker body
                            Rectangle {
                                x: 1; y: 6; width: 4; height: 6; radius: 1
                                color: root.fgPrimary
                            }
                            Canvas {
                                anchors.fill: parent
                                property color col: root.fgPrimary
                                property bool muted: root.volumePct === 0
                                onColChanged: requestPaint()
                                onMutedChanged: requestPaint()
                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.reset();
                                    ctx.fillStyle = col;
                                    ctx.strokeStyle = col;
                                    ctx.lineWidth = 1.6;
                                    ctx.lineCap = "round";
                                    // Cone
                                    ctx.beginPath();
                                    ctx.moveTo(4, 6);
                                    ctx.lineTo(9, 2.5);
                                    ctx.lineTo(9, 15.5);
                                    ctx.lineTo(4, 12);
                                    ctx.closePath();
                                    ctx.fill();
                                    if (muted) {
                                        ctx.beginPath();
                                        ctx.moveTo(12, 6); ctx.lineTo(17, 12);
                                        ctx.moveTo(17, 6); ctx.lineTo(12, 12);
                                        ctx.stroke();
                                    } else {
                                        ctx.beginPath();
                                        ctx.arc(10.5, 9, 3.2, -0.8, 0.8);
                                        ctx.stroke();
                                        ctx.beginPath();
                                        ctx.arc(10.5, 9, 6.0, -0.8, 0.8);
                                        ctx.stroke();
                                    }
                                }
                            }
                        }

                        QQC2.Slider {
                            id: volSlider
                            Layout.fillWidth: true
                            implicitHeight: 28
                            from: 0
                            to: 100
                            stepSize: 1

                            Binding on value {
                                when: !volSlider.pressed
                                value: root.volumePct
                                restoreMode: Binding.RestoreNone
                            }
                            onPressedChanged: root.isDraggingSlider = pressed || briSlider.pressed
                            onMoved: {
                                root.volumePct = Math.round(value);
                                root.cc("volume", root.volumePct);
                            }
                            background: Rectangle {
                                x: volSlider.leftPadding
                                y: volSlider.topPadding + volSlider.availableHeight / 2 - height / 2
                                implicitWidth: 200
                                implicitHeight: 10
                                width: volSlider.availableWidth
                                height: 10
                                radius: 5
                                color: root.tileBg
                                Rectangle {
                                    width: volSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 5
                                    color: root.accent
                                }
                            }
                            handle: Rectangle {
                                x: volSlider.leftPadding + volSlider.visualPosition * (volSlider.availableWidth - width)
                                y: volSlider.topPadding + volSlider.availableHeight / 2 - height / 2
                                implicitWidth: 18
                                implicitHeight: 18
                                width: 18; height: 18; radius: 9
                                color: root.accent
                                border.color: "#ffffff"; border.width: 2
                            }
                        }

                        // Settings icon to open Sound Output (speakers only) sub-view
                        Rectangle {
                            width: 28; height: 28; radius: 14
                            color: sndGearHover.hovered ? root.tileHover : root.tileBg
                            Text {
                                anchors.centerIn: parent
                                text: "⚙"
                                color: root.fgPrimary
                                font.pixelSize: 14
                            }
                            HoverHandler { id: sndGearHover }
                            TapHandler { onTapped: root.openSubView("sound") }
                        }
                    }
                }

                // Brightness slider (hidden when the screen has no backlight control)
                ColumnLayout {
                    visible: root.brightnessAvailable
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "Brightness"
                        color: root.fgPrimary
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "☀"
                            color: root.fgPrimary
                            font.pixelSize: 16
                        }

                        QQC2.Slider {
                            id: briSlider
                            Layout.fillWidth: true
                            implicitHeight: 28
                            from: 5
                            to: 100
                            stepSize: 1

                            Binding on value {
                                when: !briSlider.pressed
                                value: root.brightnessPct
                                restoreMode: Binding.RestoreNone
                            }
                            onPressedChanged: root.isDraggingSlider = pressed || volSlider.pressed
                            onMoved: {
                                root.brightnessPct = Math.round(value);
                                root.cc("brightness", root.brightnessPct);
                            }
                            background: Rectangle {
                                x: briSlider.leftPadding
                                y: briSlider.topPadding + briSlider.availableHeight / 2 - height / 2
                                implicitWidth: 200
                                implicitHeight: 10
                                width: briSlider.availableWidth
                                height: 10
                                radius: 5
                                color: root.tileBg
                                Rectangle {
                                    width: briSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 5
                                    color: root.accent
                                }
                            }
                            handle: Rectangle {
                                x: briSlider.leftPadding + briSlider.visualPosition * (briSlider.availableWidth - width)
                                y: briSlider.topPadding + briSlider.availableHeight / 2 - height / 2
                                implicitWidth: 18
                                implicitHeight: 18
                                width: 18; height: 18; radius: 9
                                color: root.accent
                                border.color: "#ffffff"; border.width: 2
                            }
                        }
                    }
                }

                // Media player card
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    radius: 14
                    color: root.tileBg

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 10

                        Text { text: "♪"; color: root.accent; font.pixelSize: 18 }

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.mediaTitle
                            color: root.fgPrimary
                            font.family: "Inter"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        Repeater {
                            model: [
                                { glyph: "⏮", cmd: "playerctl previous" },
                                { glyph: root.mediaPlaying ? "⏸" : "▶", cmd: "playerctl play-pause" },
                                { glyph: "⏭", cmd: "playerctl next" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: 26; height: 26; radius: 13
                                color: mHover.hovered ? root.tileHover : "transparent"
                                Text { anchors.centerIn: parent; text: parent.modelData.glyph; color: root.fgPrimary; font.pixelSize: 13 }
                                HoverHandler { id: mHover }
                                TapHandler { onTapped: root.runCmd(parent.modelData.cmd) }
                            }
                        }
                    }
                }
            }

            // ---------------- WI-FI SUB-VIEW ----------------
            ColumnLayout {
                visible: root.activeView === "wifi"
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        width: 30; height: 30; radius: 15
                        color: wbHover.hovered ? root.tileHover : root.tileBg
                        Text { anchors.centerIn: parent; text: "‹"; color: root.fgPrimary; font.pixelSize: 20 }
                        HoverHandler { id: wbHover }
                        TapHandler { onTapped: root.activeView = "main" }
                    }

                    Text {
                        text: "Wi-Fi"
                        color: root.fgPrimary
                        font.family: "Inter"
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }

                    QQC2.Switch {
                        checked: root.wifiOn
                        onClicked: {
                            root.wifiOn = checked;
                            root.cc("wifi-power", checked ? "on" : "off");
                        }
                    }
                }

                Text {
                    visible: root.listMessage.length > 0
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: root.listMessage
                    color: root.accent
                    font.family: "Inter"
                    font.pixelSize: 11
                }

                // Inline password input if connecting to a secured network
                RowLayout {
                    visible: root.pendingWifiSsid.length > 0
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        height: 36
                        radius: 10
                        color: root.tileBg
                        border.color: root.accent
                        border.width: 1

                        QQC2.TextField {
                            id: wifiPassInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            background: null
                            echoMode: TextInput.Password
                            placeholderText: "Password for " + root.pendingWifiSsid
                            color: root.fgPrimary
                            placeholderTextColor: root.fgMuted
                            font.family: "Inter"
                            font.pixelSize: 12
                            onAccepted: {
                                root.cc("wifi-connect", root.pendingWifiSsid, text);
                                root.pendingWifiSsid = "";
                                text = "";
                            }
                        }
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 8
                    model: root.wifiOn ? root.wifiList : []

                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width
                        height: 48
                        radius: 12
                        color: modelData.active ? root.accent : (wnHover.hovered ? root.tileHover : root.tileBg)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Text {
                                text: "ᯤ"
                                color: parent.parent.modelData.active ? "#171A27" : root.fgPrimary
                                font.pixelSize: 16
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: parent.parent.parent.modelData.ssid
                                    color: parent.parent.parent.modelData.active ? "#171A27" : root.fgPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: (parent.parent.parent.modelData.active ? "Connected • " : "") + parent.parent.parent.modelData.signal + "%"
                                    color: parent.parent.parent.modelData.active ? Qt.rgba(0.09, 0.1, 0.15, 0.78) : root.fgMuted
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                }
                            }
                        }

                        HoverHandler { id: wnHover }
                        TapHandler {
                            onTapped: {
                                if (!parent.modelData.active) {
                                    if (parent.modelData.secure && !parent.modelData.saved) {
                                        root.pendingWifiSsid = parent.modelData.ssid;
                                        wifiPassInput.forceActiveFocus();
                                    } else {
                                        root.cc("wifi-connect", parent.modelData.ssid);
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        visible: !root.wifiOn || root.wifiList.length === 0
                        anchors.centerIn: parent
                        text: root.wifiOn ? "No Wi-Fi networks found" : "Wi-Fi is turned off"
                        color: root.fgMuted
                        font.family: "Inter"
                        font.pixelSize: 13
                    }
                }
            }

            // ---------------- BLUETOOTH SUB-VIEW ----------------
            ColumnLayout {
                visible: root.activeView === "bluetooth"
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        width: 30; height: 30; radius: 15
                        color: bbHover.hovered ? root.tileHover : root.tileBg
                        Text { anchors.centerIn: parent; text: "‹"; color: root.fgPrimary; font.pixelSize: 20 }
                        HoverHandler { id: bbHover }
                        TapHandler { onTapped: root.activeView = "main" }
                    }

                    Text {
                        text: "Bluetooth"
                        color: root.fgPrimary
                        font.family: "Inter"
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }

                    QQC2.Switch {
                        checked: root.btOn
                        onClicked: {
                            root.btOn = checked;
                            root.btRun("power", "bt-power", checked ? "on" : "off");
                        }
                    }
                }

                RowLayout {
                    visible: root.btOn
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: root.btBusy === "scan" ? "Searching\u2026" : (root.listMessage || "Put new devices in pairing mode")
                        color: root.fgMuted
                        font.family: "Inter"
                        font.pixelSize: 11
                    }
                    Rectangle {
                        width: 70; height: 26; radius: 13
                        color: scanHover.hovered ? root.tileHover : root.tileBg
                        opacity: root.btBusy === "" ? 1 : 0.5
                        Text { anchors.centerIn: parent; text: "Search"; color: root.fgPrimary; font.family: "Inter"; font.pixelSize: 11 }
                        HoverHandler { id: scanHover }
                        TapHandler { onTapped: root.btRun("scan", "bt-scan") }
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 8
                    model: root.btOn ? root.btList : []

                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width
                        height: 48
                        radius: 12
                        color: modelData.connected ? root.accent : (bdHover.hovered ? root.tileHover : root.tileBg)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Text {
                                text: "ᛒ"
                                color: parent.parent.modelData.connected ? "#171A27" : root.fgPrimary
                                font.pixelSize: 16
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: parent.parent.parent.modelData.name
                                    color: parent.parent.parent.modelData.connected ? "#171A27" : root.fgPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: root.btBusy === parent.parent.parent.modelData.mac ? "Connecting\u2026" : parent.parent.parent.modelData.connected ? "Connected" : parent.parent.parent.modelData.paired ? "Tap to connect" : "Tap to pair"
                                    color: parent.parent.parent.modelData.connected ? Qt.rgba(0.09, 0.1, 0.15, 0.78) : root.fgMuted
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                }
                            }
                        }

                        HoverHandler { id: bdHover }
                        TapHandler {
                            onTapped: {
                                root.btRun(parent.modelData.mac, parent.modelData.connected ? "bt-disconnect" : "bt-connect", parent.modelData.mac);
                            }
                        }
                    }

                    Text {
                        visible: !root.btOn || root.btList.length === 0
                        anchors.centerIn: parent
                        text: root.btOn ? "No Bluetooth devices found" : "Bluetooth is turned off"
                        color: root.fgMuted
                        font.family: "Inter"
                        font.pixelSize: 13
                    }
                }
            }

            // ---------------- SOUND OUTPUT SUB-VIEW (SPEAKERS ONLY) ----------------
            ColumnLayout {
                visible: root.activeView === "sound"
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        width: 30; height: 30; radius: 15
                        color: sbHover.hovered ? root.tileHover : root.tileBg
                        Text { anchors.centerIn: parent; text: "‹"; color: root.fgPrimary; font.pixelSize: 20 }
                        HoverHandler { id: sbHover }
                        TapHandler { onTapped: root.activeView = "main" }
                    }

                    Text {
                        text: "Sound Output"
                        color: root.fgPrimary
                        font.family: "Inter"
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 8
                    model: root.sinkList

                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width
                        height: 48
                        radius: 12
                        color: modelData.active ? root.accent : (skHover.hovered ? root.tileHover : root.tileBg)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Text {
                                text: "🔊"
                                color: parent.parent.modelData.active ? "#171A27" : root.fgPrimary
                                font.pixelSize: 15
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: parent.parent.parent.modelData.name
                                    color: parent.parent.parent.modelData.active ? "#171A27" : root.fgPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: parent.parent.parent.modelData.active ? "Active output" : "Tap to switch"
                                    color: parent.parent.parent.modelData.active ? Qt.rgba(0.09, 0.1, 0.15, 0.78) : root.fgMuted
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                }
                            }
                        }

                        HoverHandler { id: skHover }
                        TapHandler {
                            onTapped: {
                                root.cc("sink", parent.modelData.id);
                            }
                        }
                    }

                    Text {
                        visible: root.sinkList.length === 0
                        anchors.centerIn: parent
                        text: "No output devices found"
                        color: root.fgMuted
                        font.family: "Inter"
                        font.pixelSize: 13
                    }
                }
            }
        }
    }
}
