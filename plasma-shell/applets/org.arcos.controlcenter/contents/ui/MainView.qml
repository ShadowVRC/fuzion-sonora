pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: view

    required property var cc      // the applet: state and actions
    readonly property color ink: cc.fgPrimary
    readonly property color dim: cc.fgMuted
    spacing: 10
    onVisibleChanged: if (visible) slide.restart()
    PageEnter { id: slide; page: view; from: -26 }
    transform: Translate { x: slide.offset }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        RoundButton {
            icon: "screenshot"; label: qsTr("Screenshot"); ink: view.ink; isDark: view.cc.isDark
            onClicked: view.cc.launch("spectacle")
        }
        RoundButton {
            icon: "timer"; label: qsTr("Timer"); ink: view.ink; isDark: view.cc.isDark
            onClicked: view.cc.openSubView("timer")
        }
        Item { Layout.fillWidth: true }
        RoundButton {
            icon: "settings"; label: qsTr("Settings"); ink: view.ink; isDark: view.cc.isDark
            onClicked: view.cc.launch("/usr/local/bin/arcos-settings")
        }
        Capsule {
            visible: view.cc.batteryPct >= 0
            implicitWidth: 42
            implicitHeight: 42
            isDark: view.cc.isDark
            interactive: false
            Accessible.name: qsTr("Battery %1 percent").arg(view.cc.batteryPct)

            Text {
                anchors.centerIn: parent
                text: view.cc.batteryPct
                color: view.cc.charging ? "#0bae1f" : view.ink
                font.family: "Inter"
                font.pixelSize: 13
                font.weight: Font.Bold
            }
        }
        RoundButton {
            icon: "power"; label: qsTr("Power"); ink: view.ink; isDark: view.cc.isDark
            onClicked: {
                view.cc.expanded = false;
                view.cc.runCmd("busctl --user call org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt promptAll");
            }
        }
    }

    Capsule {
        Layout.fillWidth: true
        Layout.preferredHeight: 58
        isDark: view.cc.isDark
        interactive: false

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 8
            spacing: 10

            Glyph {
                name: view.cc.volumePct === 0 ? "volume-mute" : view.cc.volumePct < 55 ? "volume-low" : "volume-high"
                color: view.ink
            }

            LevelSlider {
                id: volume
                Layout.fillWidth: true
                ink: view.ink
                Accessible.name: qsTr("Volume")
                onPressedChanged: view.cc.isDraggingSlider = pressed
                onMoved: {
                    view.cc.volumePct = Math.round(value);
                    view.cc.cc("volume", view.cc.volumePct);
                }
                Binding on value {
                    when: !volume.pressed
                    value: view.cc.volumePct
                    restoreMode: Binding.RestoreNone
                }
            }

            RoundButton {
                icon: "chevron"; label: qsTr("Sound output"); ink: view.ink; isDark: view.cc.isDark
                onClicked: view.cc.openSubView("sound")
            }
        }
    }

    Capsule {
        visible: view.cc.brightnessAvailable
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        isDark: view.cc.isDark
        interactive: false

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 20
            spacing: 10

            Glyph { name: "sun"; color: view.ink }

            LevelSlider {
                id: light
                Layout.fillWidth: true
                from: 5
                ink: view.ink
                Accessible.name: qsTr("Brightness")
                onPressedChanged: view.cc.isDraggingSlider = pressed
                onMoved: {
                    view.cc.brightnessPct = Math.round(value);
                    view.cc.cc("brightness", view.cc.brightnessPct);
                }
                Binding on value {
                    when: !light.pressed
                    value: view.cc.brightnessPct
                    restoreMode: Binding.RestoreNone
                }
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        rowSpacing: 10
        columnSpacing: 10

        Tile {
            ink: view.ink; dim: view.dim; isDark: view.cc.isDark; more: true
            icon: "wifi3"; title: qsTr("Wi-Fi"); active: view.cc.wifiOn
            subtitle: !view.cc.wifiAvailable ? qsTr("No adapter") : view.cc.wifiOn ? view.cc.wifiName : qsTr("Off")
            onClicked: view.cc.openSubView("wifi")
        }
        Tile {
            ink: view.ink; dim: view.dim; isDark: view.cc.isDark; more: true
            icon: "bluetooth"; title: qsTr("Bluetooth"); active: view.cc.btOn
            subtitle: !view.cc.btAvailable ? qsTr("No adapter") : view.cc.btOn ? view.cc.btName : qsTr("Off")
            onClicked: view.cc.openSubView("bluetooth")
        }
        Tile {
            ink: view.ink; dim: view.dim; isDark: view.cc.isDark
            icon: "power-mode"; title: qsTr("Power Mode")
            active: view.cc.powerProfile === "performance"
            subtitle: view.cc.powerProfile === "power-saver" ? qsTr("Power saver")
                    : view.cc.powerProfile === "performance" ? qsTr("Performance")
                    : view.cc.powerProfile === "balanced" ? qsTr("Balanced") : qsTr("Not available")
            onClicked: view.cc.cc("power-cycle")
        }
        Tile {
            ink: view.ink; dim: view.dim; isDark: view.cc.isDark
            icon: "night"; title: qsTr("Night Light"); active: view.cc.nightLightOn
            onClicked: {
                view.cc.nightLightOn = !view.cc.nightLightOn;
                view.cc.cc("night", view.cc.nightLightOn ? "on" : "off");
            }
        }
        Tile {
            ink: view.ink; dim: view.dim; isDark: view.cc.isDark
            icon: "dark"; title: qsTr("Dark Mode"); active: view.cc.isDark
            onClicked: view.cc.runCmd("/usr/local/bin/arcos-theme toggle")
        }
        Tile {
            ink: view.ink; dim: view.dim; isDark: view.cc.isDark
            icon: "dnd"; title: qsTr("Do Not Disturb"); active: view.cc.dndOn
            onClicked: view.cc.toggleDnd()
        }
    }

    Capsule {
        Layout.fillWidth: true
        Layout.preferredHeight: 50
        isDark: view.cc.isDark
        Accessible.name: apps.text
        onClicked: view.cc.openSubView("apps")

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 12

            Glyph { name: "apps"; color: view.ink }
            Text {
                id: apps
                Layout.fillWidth: true
                text: view.cc.appCount === 1 ? qsTr("1 app running in the background")
                    : qsTr("%1 apps running in the background").arg(view.cc.appCount)
                elide: Text.ElideRight
                color: view.ink
                font.family: "Inter"
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            Glyph { name: "chevron"; color: view.dim; implicitWidth: 13; implicitHeight: 13 }
        }
    }

    Item { Layout.fillHeight: true }
}
