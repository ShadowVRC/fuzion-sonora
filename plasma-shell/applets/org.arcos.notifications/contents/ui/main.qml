/*
 * ArcOS Sonora Clock & Notification Center (org.arcos.notifications)
 * Matches the Notifications design:
 *  - Dock trigger: Time + Date (with unread coral dot)
 *  - Popup card: "Notifications" header + "Clear all" pill
 *  - Real NotificationManager history list with Dismiss
 *  - Bottom "Do not disturb" toggle switch bar
 */
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.notificationmanager as NotificationManager
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property color accent: "#F28A7B"
    readonly property bool isDark: Kirigami.Theme.backgroundColor.r < 0.5
    readonly property color glassBg: isDark ? Qt.rgba(0.11, 0.13, 0.18, 0.88) : Qt.rgba(0.95, 0.95, 0.94, 0.90)
    readonly property color cardBg: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.72)
    readonly property color cardHover: isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.88)
    readonly property color borderCol: isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color fgPrimary: isDark ? "#F4F2F1" : "#25242A"
    readonly property color fgMuted: isDark ? "#B5B3BE" : "#6F6D75"

    property string clockTime: ""
    property string clockDate: ""

    NotificationManager.Settings {
        id: notifSettings
    }

    NotificationManager.Notifications {
        id: historyModel
        showExpired: true
        showDismissed: false
        showNotifications: true
        showJobs: true
        sortMode: NotificationManager.Notifications.SortByDate
        sortOrder: Qt.DescendingOrder
    }

    readonly property bool dndOn: {
        const until = notifSettings.notificationsInhibitedUntil;
        return until !== undefined && !isNaN(until.getTime()) && until.getTime() > Date.now();
    }

    function updateClock() {
        const now = new Date();
        clockTime = Qt.formatTime(now, "h:mm AP");
        clockDate = Qt.formatDate(now, "ddd, d MMM");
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

    function clearAll() {
        for (let i = historyModel.count - 1; i >= 0; i--)
            historyModel.close(historyModel.index(i, 0));
        historyModel.clear(NotificationManager.Notifications.ClearExpired);
    }

    property NotificationPopups popups: NotificationPopups {
        cardColor: root.isDark ? Qt.rgba(0.11, 0.13, 0.18, 0.96) : Qt.rgba(0.97, 0.97, 0.96, 0.97)
        borderColor: root.borderCol
        fgPrimary: root.fgPrimary
        fgMuted: root.fgMuted
        accent: root.accent
        defaultTimeout: notifSettings.popupTimeout > 0 ? notifSettings.popupTimeout : 5000
        suppressed: root.expanded || root.dndOn
        onFiled: root.filedCount++
    }
    property int filedCount: 0

    Timer {
        interval: 15000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.updateClock()
    }

    preferredRepresentation: compactRepresentation

    // Dock clock + date trigger (strict width so zero icons ever overlap behind it)
    compactRepresentation: Item {
        id: clockRoot
        implicitWidth: Math.max(88, clockCol.implicitWidth + 24)
        implicitHeight: 40
        Layout.preferredWidth: implicitWidth
        Layout.minimumWidth: implicitWidth
        Layout.maximumWidth: implicitWidth + 16
        Layout.preferredHeight: 40
        Layout.alignment: Qt.AlignVCenter
        clip: true

        Rectangle {
            anchors.fill: parent
            radius: 12
            color: cHover.hovered ? (root.isDark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.06)) : "transparent"
        }

        RowLayout {
            id: clockCol
            anchors.centerIn: parent
            spacing: 8

            Text {
                text: root.clockDate
                color: root.fgPrimary
                font.family: "Inter"
                font.pixelSize: 12
            }

            Text {
                text: root.clockTime
                color: root.fgPrimary
                font.family: "Inter"
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
        }

        Rectangle {
            id: unreadDot
            visible: historyModel.unreadNotificationsCount > 0 && !root.dndOn
            width: 7
            height: 7
            radius: 4
            color: root.accent
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 4
            anchors.rightMargin: 4
        }

        Connections {
            target: root
            function onFiledCountChanged() {
                if (Kirigami.Units.longDuration > 0) pulse.restart();
            }
        }
        SequentialAnimation {
            id: pulse
            NumberAnimation { target: unreadDot; property: "scale"; to: 1.8; duration: 110; easing.type: Easing.OutCubic }
            NumberAnimation { target: unreadDot; property: "scale"; to: 1; duration: 180; easing.type: Easing.OutCubic }
        }

        HoverHandler { id: cHover }
        TapHandler {
            onTapped: {
                root.expanded = !root.expanded;
                if (root.expanded) {
                    for (let i = 0; i < historyModel.count; i++) {
                        historyModel.setData(historyModel.index(i, 0), true, NotificationManager.Notifications.ReadRole);
                    }
                }
            }
        }
    }

    // Floating Notification Center card
    fullRepresentation: Item {
        id: centreCard
        // rise and fade in each time it opens
        transform: Translate { id: centreCardRise }
        ParallelAnimation {
            id: centreCardEnter
            NumberAnimation { target: centreCard; property: "opacity"; from: 0; to: 1; duration: Kirigami.Units.longDuration }
            NumberAnimation { target: centreCardRise; property: "y"; from: 18; to: 0; duration: Kirigami.Units.longDuration * 1.4
                              easing.type: Easing.Bezier; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] }
        }
        Connections {
            target: root
            function onExpandedChanged() { if (root.expanded) centreCardEnter.restart(); }
        }
        Component.onCompleted: centreCardEnter.start()

        Layout.preferredWidth: 360
        Layout.preferredHeight: 420

        Rectangle {
            anchors.fill: parent
            radius: 22
            color: root.glassBg
            border.color: root.borderCol
            border.width: 1

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                // Header: "Notifications" + "Clear all"
                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: "Notifications"
                        color: root.fgPrimary
                        font.family: "Inter"
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        width: clearLbl.implicitWidth + 20
                        height: 28
                        radius: 14
                        color: clrHover.hovered ? root.cardHover : root.cardBg
                        border.color: root.borderCol
                        border.width: 1
                        opacity: historyModel.count > 0 ? 1.0 : 0.45

                        Text {
                            id: clearLbl
                            anchors.centerIn: parent
                            text: "Clear all"
                            color: root.fgPrimary
                            font.family: "Inter"
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }

                        HoverHandler { id: clrHover }
                        TapHandler {
                            onTapped: if (historyModel.count > 0) root.clearAll()
                        }
                    }
                }

                // Notification list
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 10
                    model: historyModel

                    add: Transition {
                        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Kirigami.Units.longDuration > 0 ? 180 : 0 }
                    }
                    remove: Transition {
                        NumberAnimation { property: "opacity"; to: 0; duration: Kirigami.Units.longDuration > 0 ? 150 : 0 }
                    }
                    displaced: Transition {
                        NumberAnimation { property: "y"; duration: Kirigami.Units.longDuration > 0 ? 200 : 0; easing.type: Easing.OutCubic }
                        NumberAnimation { property: "opacity"; to: 1; duration: 100 }
                    }

                    delegate: Rectangle {
                        id: card
                        required property int index
                        required property string applicationName
                        required property string summary
                        required property string body
                        required property var applicationIconName
                        required property var created
                        width: ListView.view.width
                        implicitHeight: cardCol.implicitHeight + 24
                        radius: 16
                        color: root.cardBg
                        border.color: root.borderCol
                        border.width: 1

                        ColumnLayout {
                            id: cardCol
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Kirigami.Icon {
                                    width: 18
                                    height: 18
                                    source: card.applicationIconName || "dialog-information"
                                }

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: card.summary || card.applicationName || "Notification"
                                    color: root.fgPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    text: card.created ? Qt.formatTime(card.created, "h:mm AP") : ""
                                    color: root.fgMuted
                                    font.family: "Inter"
                                    font.pixelSize: 10
                                }
                            }

                            Text {
                                visible: card.body && card.body.length > 0
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: card.body
                                textFormat: Text.StyledText
                                color: root.fgMuted
                                font.family: "Inter"
                                font.pixelSize: 12
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    width: dismissLbl.implicitWidth + 18
                                    height: 24
                                    radius: 12
                                    color: dHover.hovered ? root.cardHover : Qt.rgba(0, 0, 0, root.isDark ? 0.25 : 0.06)

                                    Text {
                                        id: dismissLbl
                                        anchors.centerIn: parent
                                        text: "Dismiss"
                                        color: root.fgPrimary
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }

                                    HoverHandler { id: dHover }
                                    TapHandler {
                                        onTapped: historyModel.close(historyModel.index(card.index, 0))
                                    }
                                }
                            }
                        }
                    }

                    // Empty state
                    Item {
                        visible: historyModel.count === 0
                        anchors.fill: parent
                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 6
                            Kirigami.Icon {
                                Layout.alignment: Qt.AlignHCenter
                                width: 32
                                height: 32
                                source: "notifications"
                                color: root.fgMuted
                                opacity: 0.6
                            }
                            Text {
                                text: "No notifications"
                                color: root.fgMuted
                                font.family: "Inter"
                                font.pixelSize: 13
                            }
                        }
                    }
                }

                // Bottom Do Not Disturb bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    radius: 14
                    color: root.cardBg
                    border.color: root.borderCol
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8

                        Kirigami.Icon {
                            width: 16
                            height: 16
                            source: root.dndOn ? "notifications-disabled" : "notifications"
                            color: root.fgPrimary
                        }

                        Text {
                            text: "Do not disturb"
                            color: root.fgPrimary
                            font.family: "Inter"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            Layout.fillWidth: true
                        }

                        QQC2.Switch {
                            checked: root.dndOn
                            onToggled: root.toggleDnd()
                        }
                    }
                }
            }
        }
    }
}
