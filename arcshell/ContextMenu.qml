// ContextMenu.qml - the one ArcShell context menu (one window per screen, shown on request).
// Rounded panel in the ArcShell theme, kept inside the screen, closes on Escape or an outside click,
// Up / Down / Home / End / Enter keyboard navigation.
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    property bool open: false
    property var items: []
    property real px: 0
    property real py: 0
    property string mode: "above"
    property int current: -1

    visible: open
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: -1
    WlrLayershell.namespace: "arcshell-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function selectable(i) {
        const it = items[i];
        return !!it && !it.separator && !it.header && it.enabled !== false;
    }
    function step(delta) {
        const n = items.length;
        if (n === 0)
            return;
        let i = current;
        for (let k = 0; k < n; k++) {
            i = (i + delta + n) % n;
            if (selectable(i)) {
                current = i;
                return;
            }
        }
    }
    function close() {
        open = false;
    }
    function trigger(i) {
        if (!selectable(i))
            return;
        const run = items[i].run;
        close();
        if (run)
            run();
    }

    Connections {
        target: Menus
        function onRequested(screenName, x, y, mode, items) {
            if (!win.screen || screenName !== win.screen.name)
                return;
            win.items = items;
            win.px = x;
            win.py = y;
            win.mode = mode;
            win.current = -1;
            win.step(1);
            win.open = true;
            Qt.callLater(() => keys.forceActiveFocus());
        }
    }

    // a click anywhere outside the panel closes the menu
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: win.close()
    }

    Rectangle {
        id: panel
        readonly property real sw: win.screen ? win.screen.width : 1920
        readonly property real sh: win.screen ? win.screen.height : 1080
        width: 232
        height: column.implicitHeight + 12
        radius: Theme.radiusControl + 4
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.96)
        border.width: 1
        border.color: Theme.border
        opacity: win.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.dur } }

        x: {
            const wanted = win.mode === "above" ? win.px - width / 2 : (win.px + width > sw - 8 ? win.px - width : win.px);
            return Math.max(8, Math.min(wanted, sw - width - 8));
        }
        y: {
            let wanted;
            if (win.mode === "above")
                wanted = win.py - height;
            else
                wanted = (win.py + height > sh - 8) ? win.py - height : win.py;
            return Math.max(8, Math.min(wanted, sh - height - 8));
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons   // clicks on the panel itself do nothing
        }

        Item {
            id: keys
            anchors.fill: parent
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    win.close();
                } else if (event.key === Qt.Key_Down) {
                    win.step(1);
                } else if (event.key === Qt.Key_Up) {
                    win.step(-1);
                } else if (event.key === Qt.Key_Home) {
                    win.current = -1;
                    win.step(1);
                } else if (event.key === Qt.Key_End) {
                    win.current = 0;
                    win.step(-1);
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    win.trigger(win.current);
                } else {
                    return;
                }
                event.accepted = true;
            }
        }

        Column {
            id: column
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6

            Repeater {
                model: win.items
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    width: column.width
                    height: modelData.separator ? 9 : (modelData.header ? 40 : 34)

                    // separator line
                    Rectangle {
                        visible: !!row.modelData.separator
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        height: 1
                        color: Theme.border
                    }

                    // normal and header rows
                    Rectangle {
                        visible: !row.modelData.separator
                        anchors.fill: parent
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        radius: Theme.radiusControl - 2
                        color: (!row.modelData.header && row.index === win.current) ? Theme.elevated : "transparent"

                        Image {
                            id: rowIcon
                            visible: !!row.modelData.icon
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22
                            height: 22
                            sourceSize: Qt.size(48, 48)
                            source: row.modelData.icon ? row.modelData.icon : ""
                        }
                        Text {
                            anchors.left: rowIcon.visible ? rowIcon.right : parent.left
                            anchors.leftMargin: rowIcon.visible ? 10 : 12
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: row.modelData.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontBase
                            font.weight: row.modelData.header ? Font.DemiBold : Font.Normal
                            color: row.modelData.enabled === false ? Theme.textDim
                                   : (row.modelData.danger ? Theme.danger : Theme.text)
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: win.selectable(row.index)
                            hoverEnabled: true
                            onEntered: win.current = row.index
                            onClicked: win.trigger(row.index)
                        }
                    }
                }
            }
        }
    }
}
