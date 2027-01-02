// ArcOS log-out screen. Context values and signals are the ones Plasma's logout greeter uses.
pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root
    color: "#e6121318"
    focus: true

    signal logoutRequested()
    signal haltRequested()
    signal haltUpdateRequested()
    signal suspendRequested(int spdMethod)
    signal rebootRequested()
    signal rebootRequested2(int opt)
    signal rebootUpdateRequested()
    signal cancelRequested()
    signal lockScreenRequested()
    signal cancelSoftwareUpdateRequested()

    Keys.onEscapePressed: cancelRequested()
    MouseArea { anchors.fill: parent; onClicked: root.cancelRequested() }

    Row {
        anchors.centerIn: parent
        spacing: 44

        Repeater {
            model: [
                { key: "sleep", text: "Sleep", shape: "<path d='M20 14.5A8.5 8.5 0 0 1 9.500 4a8.500 8.500 0 1 0 10.500 10.500z'/>" },
                { key: "restart", text: "Restart", shape: "<path d='M19 12a7 7 0 1 1-2.5-5.400M17 3v4h-4'/>" },
                { key: "halt", text: "Shut Down", shape: "<path d='M12 3v8M7 6a8.5 8.5 0 1 0 10 0'/>" },
                { key: "logout", text: "Log Out", shape: "<path d='M10 4H5v16h5M9 12h11M16 8l4 4-4 4'/>" },
                { key: "cancel", text: "Cancel", shape: "<path d='M6 6l12 12M18 6L6 18'/>" }
            ]

            delegate: Column {
                id: action
                required property var modelData
                required property int index
                spacing: 14
                activeFocusOnTab: true
                focus: index === 2
                Accessible.role: Accessible.Button
                Accessible.name: modelData.text

                function run() {
                    const k = modelData.key;
                    if (k === "sleep") root.suspendRequested(2);
                    else if (k === "restart") root.rebootRequested();
                    else if (k === "halt") root.haltRequested();
                    else if (k === "logout") root.logoutRequested();
                    else root.cancelRequested();
                }
                Keys.onReturnPressed: run()
                Keys.onSpacePressed: run()
                KeyNavigation.right: KeyNavigation.tab

                Rectangle {
                    width: 88
                    height: 88
                    radius: 44
                    color: hover.hovered || action.activeFocus ? "#f28a7b" : "#26ffffff"
                    scale: tap.pressed ? 0.95 : 1
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    Image {
                        anchors.centerIn: parent
                        width: 34
                        height: 34
                        sourceSize: Qt.size(68, 68)
                        source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='white' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'>" + action.modelData.shape + "</svg>"
                    }
                    HoverHandler { id: hover }
                    TapHandler { id: tap; onTapped: action.run() }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: action.modelData.text
                    color: "white"
                    font.family: "Inter"
                    font.pixelSize: 15
                }
            }
        }
    }
}
