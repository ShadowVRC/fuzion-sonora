/*
 * ArcOS Sonora Control Center (org.arcos.controlcenter)
 * Matches the Devices Control Center design:
 *  - Header: "Devices" + Edit, Settings, Power buttons
 *  - Two wide coral pill toggles: Wi-Fi (SSID) & Bluetooth (device)
 *  - Four quick tiles: Night Light, Do Not Disturb, Theme, Screenshot
 *  - Volume & Brightness coral sliders
 *  - Media Player controls (via MPRIS / playerctl when available)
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
    readonly property color glassBg: isDark ? Qt.rgba(0.11, 0.13, 0.18, 0.88) : Qt.rgba(0.95, 0.95, 0.94, 0.90)
    readonly property color tileBg: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color tileHover: isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color borderCol: isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color fgPrimary: isDark ? "#F4F2F1" : "#25242A"
    readonly property color fgMuted: isDark ? "#B5B3BE" : "#6F6D75"

    property bool wifiOn: false
    property string wifiName: "Disconnected"
    property bool btOn: false
    property string btName: "Off"
    property bool nightLightOn: false
    property int volumePct: 70
    property int brightnessPct: 80
    property int batteryPct: 100
    property string mediaTitle: "Nothing playing"
    property string mediaArtist: ""
    property bool mediaPlaying: false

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
            if (sourceName.indexOf("__status__") !== -1) {
                const lines = out.split("\n");
                for (const line of lines) {
                    const eq = line.indexOf("=");
                    if (eq < 0) continue;
                    const k = line.slice(0, eq);
                    const v = line.slice(eq + 1);
                    if (k === "wifi_on") root.wifiOn = (v === "enabled");
                    else if (k === "wifi_name") root.wifiName = v || "Not connected";
                    else if (k === "bt_on") root.btOn = (v === "yes");
                    else if (k === "bt_name") root.btName = v || (root.btOn ? "On" : "Off");
                    else if (k === "vol") { const n = parseInt(v, 10); if (!isNaN(n)) root.volumePct = n; }
                    else if (k === "bri") { const n = parseInt(v, 10); if (!isNaN(n)) root.brightnessPct = n; }
                    else if (k === "bat") { const n = parseInt(v, 10); if (!isNaN(n)) root.batteryPct = n; }
                }
            }
            disconnectSource(sourceName);
        }
    }

    function runCmd(cmd) {
        exec.connectSource(cmd);
    }

    function refreshStatus() {
        const script = [
            "echo __status__",
            "echo wifi_on=$(nmcli radio wifi 2>/dev/null || echo disabled)",
            "echo wifi_name=$(nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | awk -F: '$1==\"yes\"{print $2; exit}')",
            "echo bt_on=$(bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2; exit}')",
            "echo bt_name=$(bluetoothctl devices Connected 2>/dev/null | sed 's/^Device [^ ]* //' | head -n1)",
            "echo vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | awk '{print int($2*100)}')",
            "echo bri=$(brightnessctl -m 2>/dev/null | awk -F, '{gsub(/%/,\"\",$4); print $4}')",
            "echo bat=$(cat /sys/class/power_supply/BAT*/capacity 2>/dev/null | head -n1)"
        ].join("; ");
        runCmd("sh -c '" + script + "'");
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
        if (expanded) refreshStatus();
    }

    Timer {
        interval: 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshStatus()
    }

    preferredRepresentation: compactRepresentation

    // Compact tray pill on the dock: Wi-Fi, Volume, Battery
    compactRepresentation: Rectangle {
        implicitWidth: trayRow.implicitWidth + 20
        implicitHeight: 34
        radius: 17
        color: trayHover.hovered ? root.tileHover : root.tileBg
        border.color: root.borderCol
        border.width: 1
        Layout.alignment: Qt.AlignVCenter

        RowLayout {
            id: trayRow
            anchors.centerIn: parent
            spacing: 10

            Kirigami.Icon {
                width: 16
                height: 16
                source: root.wifiOn ? "network-wireless-signal-good" : "network-wireless-disconnected"
                color: root.fgPrimary
            }
            Kirigami.Icon {
                width: 16
                height: 16
                source: root.volumePct === 0 ? "audio-volume-muted" : (root.volumePct < 50 ? "audio-volume-medium" : "audio-volume-high")
                color: root.fgPrimary
            }
            Kirigami.Icon {
                width: 16
                height: 16
                source: root.batteryPct < 20 ? "battery-low" : "battery-good"
                color: root.fgPrimary
            }
        }

        HoverHandler { id: trayHover }
        TapHandler { onTapped: root.expanded = !root.expanded }
    }

    // Floating Control Center popup card
    fullRepresentation: Item {
        Layout.preferredWidth: 360
        Layout.preferredHeight: 410

        Rectangle {
            anchors.fill: parent
            radius: 22
            color: root.glassBg
            border.color: root.borderCol
            border.width: 1

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                // Header row: "Devices" + Edit, Settings, Power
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

                    Repeater {
                        model: [
                            { icon: "edit-entry", tip: "Edit", cmd: "systemsettings kcm_plasmasearch" },
                            { icon: "configure", tip: "Settings", cmd: "systemsettings" },
                            { icon: "system-shutdown", tip: "Power", cmd: "qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptAll || qdbus org.kde.LogoutPrompt /LogoutPrompt promptAll" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: 30
                            height: 30
                            radius: 15
                            color: hHover.hovered ? root.tileHover : root.tileBg
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                source: parent.modelData.icon
                                color: root.fgPrimary
                            }
                            HoverHandler { id: hHover }
                            TapHandler {
                                onTapped: {
                                    root.runCmd(parent.modelData.cmd);
                                    root.expanded = false;
                                }
                            }
                        }
                    }
                }

                // Primary connectivity pills: Wi-Fi & Bluetooth
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    // Wi-Fi pill
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62
                        radius: 16
                        color: root.wifiOn ? root.accent : root.tileBg
                        Behavior on color { ColorAnimation { duration: 150 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            spacing: 10

                            Kirigami.Icon {
                                width: 20
                                height: 20
                                source: root.wifiOn ? "network-wireless-signal-good" : "network-wireless-off"
                                color: root.wifiOn ? "#171A27" : root.fgPrimary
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
                        }

                        TapHandler {
                            onTapped: {
                                const next = root.wifiOn ? "off" : "on";
                                root.wifiOn = !root.wifiOn;
                                root.runCmd("nmcli radio wifi " + next);
                            }
                        }
                    }

                    // Bluetooth pill
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62
                        radius: 16
                        color: root.btOn ? root.accent : root.tileBg
                        Behavior on color { ColorAnimation { duration: 150 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            spacing: 10

                            Kirigami.Icon {
                                width: 20
                                height: 20
                                source: root.btOn ? "network-bluetooth-activated" : "network-bluetooth"
                                color: root.btOn ? "#171A27" : root.fgPrimary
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
                        }

                        TapHandler {
                            onTapped: {
                                const next = root.btOn ? "off" : "on";
                                root.btOn = !root.btOn;
                                root.runCmd("bluetoothctl power " + next);
                            }
                        }
                    }
                }

                // Four square quick tiles: Night Light, Do Not Disturb, Theme, Screenshot
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Repeater {
                        model: [
                            { id: "night", icon: "redshift-status-on", label: "Night Light", active: root.nightLightOn },
                            { id: "dnd", icon: "notifications-disabled", label: "Do Not\nDisturb", active: root.dndOn },
                            { id: "theme", icon: root.isDark ? "weather-clear-night" : "weather-clear", label: "Theme", active: false },
                            { id: "shot", icon: "camera-photo", label: "Screenshot", active: false }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 74
                            radius: 16
                            color: modelData.active ? root.accent : (qHover.hovered ? root.tileHover : root.tileBg)
                            Behavior on color { ColorAnimation { duration: 140 } }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 6
                                width: parent.width - 8

                                Kirigami.Icon {
                                    Layout.alignment: Qt.AlignHCenter
                                    width: 20
                                    height: 20
                                    source: parent.parent.modelData.icon
                                    color: parent.parent.modelData.active ? "#171A27" : root.fgPrimary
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
                                        root.runCmd("busctl --user call org.kde.KWin /org/kde/KWin/NightLight org.kde.KWin.NightLight preview u 0");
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

                // Volume slider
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

                        Kirigami.Icon {
                            width: 18
                            height: 18
                            source: root.volumePct === 0 ? "audio-volume-muted" : "audio-volume-high"
                            color: root.fgPrimary
                        }

                        QQC2.Slider {
                            id: volSlider
                            Layout.fillWidth: true
                            from: 0
                            to: 100
                            value: root.volumePct
                            onMoved: {
                                root.volumePct = Math.round(value);
                                root.runCmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ " + (root.volumePct / 100.0).toFixed(2));
                            }
                            background: Rectangle {
                                x: volSlider.leftPadding
                                y: volSlider.topPadding + volSlider.availableHeight / 2 - height / 2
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
                                width: 18
                                height: 18
                                radius: 9
                                color: root.accent
                                border.color: "#ffffff"
                                border.width: 2
                            }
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

                        Kirigami.Icon {
                            width: 18
                            height: 18
                            source: "display-brightness-symbolic"
                            color: root.fgPrimary
                        }

                        QQC2.Slider {
                            id: briSlider
                            Layout.fillWidth: true
                            from: 5
                            to: 100
                            value: root.brightnessPct
                            onMoved: {
                                root.brightnessPct = Math.round(value);
                                root.runCmd("brightnessctl set " + root.brightnessPct + "%");
                            }
                            background: Rectangle {
                                x: briSlider.leftPadding
                                y: briSlider.topPadding + briSlider.availableHeight / 2 - height / 2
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
                                width: 18
                                height: 18
                                radius: 9
                                color: root.accent
                                border.color: "#ffffff"
                                border.width: 2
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
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        Rectangle {
                            width: 34
                            height: 34
                            radius: 8
                            color: root.tileHover
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                source: "multimedia-audio-player"
                                color: root.fgPrimary
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.mediaArtist ? (root.mediaTitle + " — " + root.mediaArtist) : root.mediaTitle
                            color: root.fgPrimary
                            font.family: "Inter"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        Repeater {
                            model: [
                                { icon: "media-skip-backward", cmd: "playerctl previous" },
                                { icon: root.mediaPlaying ? "media-playback-pause" : "media-playback-start", cmd: "playerctl play-pause" },
                                { icon: "media-skip-forward", cmd: "playerctl next" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: 26
                                height: 26
                                radius: 13
                                color: mHover.hovered ? root.tileHover : "transparent"
                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: 15
                                    height: 15
                                    source: parent.modelData.icon
                                    color: root.fgPrimary
                                }
                                HoverHandler { id: mHover }
                                TapHandler { onTapped: root.runCmd(parent.modelData.cmd) }
                            }
                        }
                    }
                }
            }
        }
    }
}
