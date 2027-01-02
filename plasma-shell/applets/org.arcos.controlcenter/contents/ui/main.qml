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
    property string powerProfile: ""
    property int batteryPct: -1
    property bool charging: false
    property int appCount: 0
    property var appList: []
    // dock status icons
    property int trayVolume: 0
    property bool trayMuted: false
    property int trayWifi: -1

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
            root.powerProfile = d.powerProfile;
            root.batteryPct = d.battery;
            root.charging = d.charging;
            root.appCount = d.appCount;
            return;
        }
        if (d.kind === "tray") {
            root.trayVolume = d.volume;
            root.trayMuted = d.muted;
            root.trayWifi = d.wifi;
            root.batteryPct = d.battery;
            root.charging = d.charging;
            return;
        }
        if (d.kind === "done") return;
        root.listMessage = d.message || "";
        if (d.kind === "wifi") root.wifiList = d.rows;
        else if (d.kind === "bt") { root.btList = d.rows; root.btOn = d.on; root.btBusy = ""; }
        else if (d.kind === "sinks") root.sinkList = d.rows;
        else if (d.kind === "apps") root.appList = d.rows;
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
        else if (viewName === "apps") cc("apps");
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

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.cc("tray")
    }

    compactRepresentation: StatusCluster {
        ink: root.fgPrimary
        hoverColor: root.tileHover
        volume: root.trayVolume
        muted: root.trayMuted
        wifi: root.trayWifi
        battery: root.batteryPct
        charging: root.charging
        onClicked: root.expanded = !root.expanded
    }

    // Floating Control Center popup card with expandable sub-views
    fullRepresentation: Item {
        id: panelCard
        // rise and fade in each time it opens
        transform: Translate { id: panelCardRise }
        ParallelAnimation {
            id: panelCardEnter
            NumberAnimation { target: panelCard; property: "opacity"; from: 0; to: 1; duration: Kirigami.Units.longDuration }
            NumberAnimation { target: panelCardRise; property: "y"; from: 18; to: 0; duration: Kirigami.Units.longDuration * 1.4
                              easing.type: Easing.Bezier; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] }
        }
        Connections {
            target: root
            function onExpandedChanged() { if (root.expanded) panelCardEnter.restart(); }
        }
        Component.onCompleted: panelCardEnter.start()

        Layout.preferredWidth: 360
        Layout.preferredHeight: 430
        Layout.minimumWidth: 340
        Layout.minimumHeight: 410

        Rectangle {
            anchors.fill: parent
            color: "transparent"

            // ---------------- MAIN VIEW ----------------
            MainView {
                visible: root.activeView === "main"
                anchors.fill: parent
                anchors.margins: 14
                cc: root
            }

            // ---------------- TIMER AND BACKGROUND APPS ----------------
            ExtraView {
                visible: root.activeView === "timer" || root.activeView === "apps"
                anchors.fill: parent
                anchors.margins: 14
                cc: root
            }

            // ---------------- WI-FI SUB-VIEW ----------------
            ColumnLayout {
                id: sub1
                onVisibleChanged: if (visible) sub1In.restart()
                PageEnter { id: sub1In; page: sub1; from: 26 }
                transform: Translate { x: sub1In.offset }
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
                id: sub2
                onVisibleChanged: if (visible) sub2In.restart()
                PageEnter { id: sub2In; page: sub2; from: 26 }
                transform: Translate { x: sub2In.offset }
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
                id: sub3
                onVisibleChanged: if (visible) sub3In.restart()
                PageEnter { id: sub3In; page: sub3; from: 26 }
                transform: Translate { x: sub3In.offset }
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
