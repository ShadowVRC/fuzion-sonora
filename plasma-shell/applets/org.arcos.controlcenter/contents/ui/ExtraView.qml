pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: view

    required property var cc
    readonly property bool timer: cc.activeView === "timer"
    spacing: 10
    onVisibleChanged: if (visible) slide.restart()
    PageEnter { id: slide; page: view; from: 26 }
    transform: Translate { x: slide.offset }

    RowLayout {
        spacing: 10

        RoundButton {
            icon: "chevron"; label: qsTr("Back"); rotation: 180
            ink: view.cc.fgPrimary; isDark: view.cc.isDark
            onClicked: view.cc.activeView = "main"
        }
        Text {
            text: view.timer ? qsTr("Timer") : qsTr("Background apps")
            color: view.cc.fgPrimary
            font.family: "Inter"
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }
    }

    Repeater {
        model: view.timer ? [1, 5, 10, 25] : []

        delegate: Capsule {
            id: preset
            required property int modelData
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            isDark: view.cc.isDark
            onClicked: {
                view.cc.cc("timer-start", preset.modelData * 60);
                view.cc.expanded = false;
            }

            Text {
                anchors.centerIn: parent
                text: preset.modelData === 1 ? qsTr("1 minute") : qsTr("%1 minutes").arg(preset.modelData)
                color: view.cc.fgPrimary
                font.family: "Inter"
                font.pixelSize: 13
            }
        }
    }

    ListView {
        visible: !view.timer
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 8
        clip: true
        model: view.timer ? [] : view.cc.appList

        delegate: Capsule {
            id: app
            required property var modelData
            width: ListView.view.width
            height: 48
            isDark: view.cc.isDark
            Accessible.name: app.modelData.name
            onClicked: {
                view.cc.expanded = false;
                view.cc.cc("app-open", app.modelData.service, app.modelData.path);
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 10

                Kirigami.Icon {
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    source: app.modelData.icon
                    fallback: "application-x-executable"
                }
                Text {
                    Layout.fillWidth: true
                    text: app.modelData.name
                    elide: Text.ElideRight
                    color: view.cc.fgPrimary
                    font.family: "Inter"
                    font.pixelSize: 13
                }
            }
        }
    }

    Item {
        visible: view.timer
        Layout.fillHeight: true
    }
}
