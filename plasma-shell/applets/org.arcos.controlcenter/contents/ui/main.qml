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
    property var wifiList: []
    property var btList: []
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
            const out = (data["stdout"] || "").trim();
            if (sourceName.indexOf("__arcos_cc_status__") !== -1) {
                for (const line of out.split("\n")) {
                    const eq = line.indexOf("=");
                    if (eq < 0) continue;
                    const k = line.slice(0, eq);
                    const v = line.slice(eq + 1);
                    if (k === "wifi_on") root.wifiOn = (v === "enabled");
                    else if (k === "wifi_name") root.wifiName = v || (root.wifiOn ? "Not connected" : "Off");
                    else if (k === "bt_on") root.btOn = (v === "yes");
                    else if (k === "bt_name") root.btName = v || (root.btOn ? "On" : "Off");
                    else if (k === "vol") { const n = parseInt(v, 10); if (!isNaN(n)) root.volumePct = n; }
                    else if (k === "bri") { const n = parseInt(v, 10); if (!isNaN(n)) root.brightnessPct = n; }
                    else if (k === "mtitle") root.mediaTitle = v || "Nothing playing";
                    else if (k === "mstate") root.mediaPlaying = (v === "Playing");
                }
            } else if (sourceName.indexOf("__arcos_wifi_list__") !== -1) {
                const seen = {};
                const rows = [];
                for (const line of out.split("\n")) {
                    if (!line || line === "__arcos_wifi_list__") continue;
                    const parts = line.split(":");
                    if (parts.length < 4) continue;
                    const inUse = parts[0] === "*";
                    const ssid = parts[1];
                    const sig = parts[2] || "0";
                    const sec = parts.slice(3).join(":");
                    if (!ssid || seen[ssid]) continue;
                    seen[ssid] = true;
                    rows.push({ ssid: ssid, signal: parseInt(sig, 10) || 0, security: sec, active: inUse });
                }
                rows.sort((a, b) => (b.active - a.active) || (b.signal - a.signal));
                root.wifiList = rows;
            } else if (sourceName.indexOf("__arcos_bt_list__") !== -1) {
                const rows = [];
                for (const line of out.split("\n")) {
                    if (!line || line === "__arcos_bt_list__") continue;
                    const parts = line.split("|");
                    if (parts.length < 3) continue;
                    rows.push({ mac: parts[0], name: parts[1], connected: parts[2] === "yes" });
                }
                root.btList = rows;
            } else if (sourceName.indexOf("__arcos_sink_list__") !== -1) {
                const rows = [];
                for (const line of out.split("\n")) {
                    if (!line || line === "__arcos_sink_list__") continue;
                    const parts = line.split("|");
                    if (parts.length < 3) continue;
                    rows.push({ id: parts[0], name: parts[1], active: parts[2] === "*" });
                }
                root.sinkList = rows;
            }
            disconnectSource(sourceName);
        }
    }

    function runCmd(cmd) {
        exec.connectSource(cmd);
    }

    function refreshStatus() {
        const s = [
            "echo __arcos_cc_status__",
            "echo wifi_on=$(nmcli radio wifi 2>/dev/null || echo disabled)",
            "echo wifi_name=$(nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | awk -F: '$1==\"yes\"{print $2; exit}')",
            "echo bt_on=$(bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2; exit}')",
            "echo bt_name=$(bluetoothctl devices Connected 2>/dev/null | sed 's/^Device [^ ]* //' | head -n1)",
            "echo vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | awk '{print int($2*100)}')",
            "echo bri=$(brightnessctl -m 2>/dev/null | awk -F, '{gsub(/%/,\"\",$5); print $5}')",
            "echo mtitle=$(playerctl metadata --format '{{title}} — {{artist}}' 2>/dev/null | sed 's/ — $//')",
            "echo mstate=$(playerctl status 2>/dev/null)"
        ].join("; ");
        runCmd("sh -c '" + s + "'");
    }

    function loadWifiList() {
        runCmd("sh -c 'echo __arcos_wifi_list__; nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list 2>/dev/null'");
    }

    function loadBtList() {
        const cmd = "sh -c 'echo __arcos_bt_list__; bluetoothctl devices 2>/dev/null | while read -r _ mac name; do "
                  + "conn=$(bluetoothctl info \"$mac\" 2>/dev/null | awk \"/Connected:/{print \\$2; exit}\"); "
                  + "echo \"$mac|$name|${conn:-no}\"; done'";
        runCmd(cmd);
    }

    function loadSinkList() {
        // Output devices (speakers/sinks) ONLY — never microphones/sources
        const cmd = "python3 -c '\n"
                  + "import re, subprocess\n"
                  + "print(\"__arcos_sink_list__\")\n"
                  + "out = subprocess.getoutput(\"wpctl status 2>/dev/null\")\n"
                  + "in_sinks = False\n"
                  + "for line in out.splitlines():\n"
                  + "    if \"Sinks:\" in line: in_sinks = True; continue\n"
                  + "    if in_sinks:\n"
                  + "        if not line.strip() or any(h in line for h in (\"Sources:\", \"Sink endpoints:\", \"Filters:\", \"Streams:\", \"Video\")):\n"
                  + "            if \"Sources:\" in line or \"Video\" in line or \"Filters:\" in line or \"Streams:\" in line: break\n"
                  + "            continue\n"
                  + "        m = re.search(r\"(\\*?)\\s*(\\d+)\\.\\s+([^\\[]+)\", line)\n"
                  + "        if m:\n"
                  + "            star, sid, name = m.group(1), m.group(2), m.group(3).strip()\n"
                  + "            print(f\"{sid}|{name}|{star}\")\n"
                  + "'";
        runCmd(cmd);
    }

    function openSubView(viewName) {
        root.activeView = viewName;
        root.pendingWifiSsid = "";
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
                                root.expanded = false;
                                root.runCmd("/usr/local/bin/arcos-settings");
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
                                root.runCmd("qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptAll");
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
                                    text: root.wifiOn ? root.wifiName : "Off"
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
                                    text: root.btName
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
                                        if (root.nightLightOn) {
                                            root.runCmd("busctl --user call org.kde.KWin /org/kde/KWin/NightLight org.kde.KWin.NightLight preview u 3800");
                                        } else {
                                            root.runCmd("busctl --user call org.kde.KWin /org/kde/KWin/NightLight org.kde.KWin.NightLight stopPreview");
                                        }
                                    } else if (id === "dnd") {
                                        root.toggleDnd();
                                    } else if (id === "theme") {
                                        root.runCmd("/usr/local/bin/arcos-theme toggle");
                                    } else if (id === "shot") {
                                        root.expanded = false;
                                        root.runCmd("spectacle");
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
                            interactive: true
                            from: 0
                            to: 100
                            stepSize: 1
                            value: root.volumePct
                            onPressedChanged: root.isDraggingSlider = pressed || briSlider.pressed
                            onMoved: {
                                root.volumePct = Math.round(value);
                                root.runCmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ " + (root.volumePct / 100.0).toFixed(2) + " 2>/dev/null || pactl set-sink-volume @DEFAULT_SINK@ " + root.volumePct + "% 2>/dev/null");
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

                // Brightness slider
                ColumnLayout {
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
                            interactive: true
                            from: 5
                            to: 100
                            stepSize: 1
                            value: root.brightnessPct
                            onPressedChanged: root.isDraggingSlider = pressed || volSlider.pressed
                            onMoved: {
                                root.brightnessPct = Math.round(value);
                                root.runCmd("brightnessctl set " + root.brightnessPct + "% 2>/dev/null || busctl --user call org.kde.Solid.PowerManagement /org/kde/Solid/PowerManagement/Actions/BrightnessControl org.kde.Solid.PowerManagement.Actions.BrightnessControl setBrightness i " + root.brightnessPct + " 2>/dev/null");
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
                            root.runCmd("nmcli radio wifi " + (checked ? "on" : "off"));
                            if (checked) root.loadWifiList();
                        }
                    }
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
                                const s = root.pendingWifiSsid.replace(/'/g, "'\\''");
                                const p = text.replace(/'/g, "'\\''");
                                root.runCmd("nmcli dev wifi connect '" + s + "' password '" + p + "'");
                                root.pendingWifiSsid = "";
                                text = "";
                                root.loadWifiList();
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
                                    if (parent.modelData.security && parent.modelData.security !== "--") {
                                        root.pendingWifiSsid = parent.modelData.ssid;
                                        wifiPassInput.forceActiveFocus();
                                    } else {
                                        const s = parent.modelData.ssid.replace(/'/g, "'\\''");
                                        root.runCmd("nmcli dev wifi connect '" + s + "'");
                                        root.loadWifiList();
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
                            root.runCmd("bluetoothctl power " + (checked ? "on" : "off"));
                            if (checked) root.loadBtList();
                        }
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
                                    text: parent.parent.parent.modelData.connected ? "Connected" : "Tap to connect"
                                    color: parent.parent.parent.modelData.connected ? Qt.rgba(0.09, 0.1, 0.15, 0.78) : root.fgMuted
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                }
                            }
                        }

                        HoverHandler { id: bdHover }
                        TapHandler {
                            onTapped: {
                                const action = parent.modelData.connected ? "disconnect " : "connect ";
                                root.runCmd("bluetoothctl " + action + parent.modelData.mac);
                                root.loadBtList();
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
                                root.runCmd("wpctl set-default " + parent.modelData.id);
                                root.loadSinkList();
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
