/*
 * Incoming notification pop-ups. They rise out of the clock, and on timeout sink back
 * into it, where the same notification is waiting in the Notification Center.
 * Dismiss slides a pop-up off to the side and removes it from history too.
 */
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import org.kde.layershell 1.0 as LayerShell
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as NotificationManager

// The compositor places this in the bottom right corner, above the dock and above all windows.
Window {
    id: popups

    required property color cardColor
    required property color borderColor
    required property color fgPrimary
    required property color fgMuted
    required property color accent
    required property int defaultTimeout
    // true while the Notification Center is open or Do Not Disturb is on
    required property bool suppressed

    signal filed() // a pop-up timed out and went into the Notification Center

    // Reduce motion sets Plasma's animation factor to 0
    readonly property bool animate: Kirigami.Units.longDuration > 0
    readonly property int enterMs: animate ? 260 : 0
    readonly property int exitMs: animate ? 200 : 0
    readonly property var easeOut: [0.23, 1, 0.32, 1, 1, 1]
    readonly property int pad: 12
    property bool showing: false

    LayerShell.Window.scope: "arcos-notifications"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorRight
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.activateOnShow: false

    color: "transparent"
    width: body.width
    height: body.height
    flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
    visible: showing && !suppressed

    // Grow at once, shrink after the exit animation so nothing gets cut off
    function fit() {
        const wanted = Math.max(1, Math.ceil(list.contentHeight) + pad * 2);
        if (wanted > body.height) body.height = wanted;
        if (list.count > 0) popups.showing = true;
        settle.restart();
    }
    property Timer settle: Timer {
        interval: 320
        onTriggered: {
            body.height = Math.max(1, Math.ceil(list.contentHeight) + popups.pad * 2);
            popups.showing = list.count > 0;
        }
    }

    property NotificationManager.Notifications popupModel: NotificationManager.Notifications {
        id: popupModel
        limit: 3
        urgencies: NotificationManager.Notifications.LowUrgency | NotificationManager.Notifications.NormalUrgency | NotificationManager.Notifications.CriticalUrgency
        showExpired: false
        showDismissed: false
        showAddedDuringInhibition: false
        showNotifications: true
        showJobs: false
        sortMode: NotificationManager.Notifications.SortByDate
        sortOrder: Qt.DescendingOrder
    }

    Item {
        id: body
        width: 360 + popups.pad * 2
        height: 1
        clip: true

        ListView {
            id: list
            // a fixed tall viewport, so cards are always created; the window shows its lower part
            x: popups.pad
            width: 360
            height: 640
            anchors.bottom: parent.bottom
            anchors.bottomMargin: popups.pad
            verticalLayoutDirection: ListView.BottomToTop
            spacing: 10
            interactive: false
            model: popupModel
            onCountChanged: popups.fit()
            onContentHeightChanged: popups.fit()

            add: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: popups.enterMs }
                    NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: popups.enterMs; easing.type: Easing.Bezier; easing.bezierCurve: popups.easeOut }
                    NumberAnimation { property: "lift"; from: 28; to: 0; duration: popups.enterMs; easing.type: Easing.Bezier; easing.bezierCurve: popups.easeOut }
                }
            }
            remove: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; to: 0; duration: popups.exitMs }
                    NumberAnimation { property: "scale"; to: 0.9; duration: popups.exitMs; easing.type: Easing.Bezier; easing.bezierCurve: popups.easeOut }
                    NumberAnimation { property: "lift"; to: 44; duration: popups.exitMs; easing.type: Easing.Bezier; easing.bezierCurve: popups.easeOut }
                }
            }
            displaced: Transition {
                NumberAnimation { property: "y"; duration: popups.enterMs; easing.type: Easing.Bezier; easing.bezierCurve: popups.easeOut }
                // finish an entrance that was interrupted by a newer notification
                NumberAnimation { properties: "opacity,scale"; to: 1; duration: popups.enterMs }
                NumberAnimation { property: "lift"; to: 0; duration: popups.enterMs }
            }

            delegate: Rectangle {
                id: toast

                required property int index
                required property string summary
                required property var body
                required property string applicationName
                required property var applicationIconName
                required property var timeout
                required property var urgency
                required property var hasDefaultAction
                required property var actionNames
                required property var actionLabels

                property real lift: 0
                property bool leaving: false
                readonly property bool critical: urgency === NotificationManager.Notifications.CriticalUrgency

                function modelIndex() { return popupModel.index(toast.index, 0); }
                function dismiss() {
                    if (leaving) return;
                    leaving = true;
                    slideOut.start();
                }

                width: ListView.view.width
                implicitHeight: col.implicitHeight + 24
                radius: 18
                color: popups.cardColor
                border.width: 1
                border.color: critical ? popups.accent : popups.borderColor
                transformOrigin: Item.BottomRight
                transform: Translate { id: shift; y: toast.lift }

                NumberAnimation {
                    id: slideOut
                    target: toast
                    property: "x"
                    to: toast.width + popups.pad * 2
                    duration: popups.exitMs
                    easing.type: Easing.Bezier
                    easing.bezierCurve: popups.easeOut
                    onFinished: popupModel.close(toast.modelIndex())
                }

                // Critical notifications stay until you act. Hovering pauses the countdown.
                Timer {
                    interval: toast.timeout > 0 ? toast.timeout : popups.defaultTimeout
                    running: popups.visible && !hover.hovered && !toast.leaving && !toast.critical && toast.timeout !== 0
                    onTriggered: {
                        popups.filed();
                        popupModel.expire(toast.modelIndex());
                    }
                }

                HoverHandler { id: hover }
                TapHandler {
                    enabled: toast.hasDefaultAction === true
                    onTapped: popupModel.invokeDefaultAction(toast.modelIndex())
                }

                ColumnLayout {
                    id: col
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Kirigami.Icon {
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            source: toast.applicationIconName || "dialog-information"
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: toast.summary || toast.applicationName
                            color: popups.fgPrimary
                            font.family: "Inter"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "\u2715"
                            color: popups.fgMuted
                            font.pixelSize: 13
                            Accessible.role: Accessible.Button
                            Accessible.name: "Dismiss"
                            TapHandler {
                                margin: 10
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: toast.dismiss()
                            }
                        }
                    }

                    Text {
                        visible: text.length > 0
                        Layout.fillWidth: true
                        text: toast.body || ""
                        textFormat: Text.StyledText
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        color: popups.fgMuted
                        font.family: "Inter"
                        font.pixelSize: 12
                    }

                    Flow {
                        visible: (toast.actionNames || []).length > 0
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: toast.actionNames || []
                            delegate: Rectangle {
                                id: actionButton
                                required property int index
                                required property string modelData
                                width: actionText.implicitWidth + 22
                                height: 26
                                radius: 13
                                color: actionHover.hovered ? popups.accent : popups.borderColor
                                scale: actionTap.pressed ? 0.97 : 1
                                Behavior on scale { NumberAnimation { duration: popups.animate ? 120 : 0 } }
                                Text {
                                    id: actionText
                                    anchors.centerIn: parent
                                    text: toast.actionLabels[actionButton.index] || ""
                                    color: actionHover.hovered ? "#171A27" : popups.fgPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                }
                                HoverHandler { id: actionHover }
                                TapHandler {
                                    id: actionTap
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    onTapped: popupModel.invokeAction(toast.modelIndex(), actionButton.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
