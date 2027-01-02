/*
 * ArcOS Live Bar: a pill in the dock while music, video or a timer is active.
 * Media comes from Plasma's MPRIS model (semi-private: re-check on every Plasma upgrade).
 * Timers are files written by arcos-cc, watched, not polled.
 */
pragma ComponentBehavior: Bound

import QtCore
import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.private.mpris as Mpris

PlasmoidItem {
    id: root

    readonly property var player: mpris.currentPlayer
    readonly property bool hasMedia: player !== null && player.track !== ""
                                     && player.playbackStatus !== Mpris.PlaybackStatus.Stopped
    readonly property bool playing: hasMedia && player.playbackStatus === Mpris.PlaybackStatus.Playing
    readonly property string cache: StandardPaths.writableLocation(StandardPaths.GenericCacheLocation)
    property real timerEnd: 0        // ms since 1970, 0 = no timer
    property real now: Date.now()
    readonly property bool hasTimer: timerEnd > now
    readonly property bool active: hasMedia || hasTimer
    readonly property bool isDark: Kirigami.Theme.backgroundColor.r < 0.5
    readonly property color ink: isDark ? "#f4f2f1" : "#25242a"
    readonly property color dim: isDark ? "#b5b3be" : "#5f5d65"
    readonly property color soft: Qt.alpha(ink, 0.14)
    readonly property color warm: isDark ? "#ffb14d" : "#8a4b00"
    readonly property color wave: isDark ? "#f28a7b" : "#b8483a"

    function clock(seconds) {
        const s = Math.max(0, Math.round(seconds));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    function readTimer() {
        root.now = Date.now();
        root.timerEnd = timers.count > 0 ? Number(String(timers.get(0, "fileName")).split("-")[0]) : 0;
    }

    preferredRepresentation: compactRepresentation
    Plasmoid.status: active ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus
    onActiveChanged: if (!active) expanded = false

    Mpris.Mpris2Model { id: mpris }

    FolderListModel {
        id: timers
        nameFilters: ["*.arctimer"]
        showDirs: false
        onCountChanged: root.readTimer()
    }

    // the folder has to exist before it can be watched
    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: source => {
            disconnectSource(source);
            if (source.startsWith("mkdir")) timers.folder = root.cache + "/arcos/timers";
        }
        Component.onCompleted: connectSource("mkdir -p \"$HOME/.cache/arcos/timers\"")
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.timerEnd > 0 || (root.expanded && root.playing)
        onTriggered: {
            root.now = Date.now();
            if (root.expanded && root.player) root.player.updatePosition();
        }
    }

    onExpandedChanged: if (expanded && player) player.updatePosition()

    compactRepresentation: Item {
        id: compact

        readonly property int pillWidth: root.active ? pill.width : 0
        implicitWidth: pillWidth
        implicitHeight: 40
        Layout.minimumWidth: pillWidth
        Layout.preferredWidth: pillWidth
        Layout.maximumWidth: pillWidth
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Live bar")

        Rectangle {
            id: pill
            anchors.centerIn: parent
            visible: root.active
            width: content.implicitWidth + 16
            height: 32
            radius: 16
            color: root.isDark ? "#1b1416" : "#ffffff"
            border.width: 1
            border.color: root.soft
            scale: tap.pressed ? 0.97 : 1
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            Row {
                id: content
                anchors.centerIn: parent
                spacing: 10

                Image {
                    visible: root.hasMedia && status === Image.Ready
                    width: 24
                    height: 24
                    sourceSize: Qt.size(48, 48)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    source: root.hasMedia ? root.player.artUrl : ""
                }
                Bars {
                    visible: root.hasMedia
                    ink: root.wave
                    anchors.verticalCenter: parent.verticalCenter
                    running: root.playing && compact.visible
                }
                Text {
                    visible: root.hasTimer
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.clock((root.timerEnd - root.now) / 1000)
                    color: root.warm
                    font.family: "Inter"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }
        }

        TapHandler { id: tap; onTapped: root.expanded = !root.expanded }
    }

    fullRepresentation: Rectangle {
        id: liveCard
        // rise and fade in each time it opens
        transform: Translate { id: liveCardRise }
        ParallelAnimation {
            id: liveCardEnter
            NumberAnimation { target: liveCard; property: "opacity"; from: 0; to: 1; duration: Kirigami.Units.longDuration }
            NumberAnimation { target: liveCardRise; property: "y"; from: 18; to: 0; duration: Kirigami.Units.longDuration * 1.4
                              easing.type: Easing.Bezier; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] }
        }
        Connections {
            target: root
            function onExpandedChanged() { if (root.expanded) liveCardEnter.restart(); }
        }
        Component.onCompleted: liveCardEnter.start()

        Layout.minimumWidth: 330
        Layout.preferredWidth: 330
        Layout.minimumHeight: column.implicitHeight + 32
        Layout.preferredHeight: Layout.minimumHeight
        Layout.maximumHeight: Layout.minimumHeight
        radius: 24
        color: root.isDark ? "#f21f1d24" : "#f2f7f6f4"

        ColumnLayout {
            id: column
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            RowLayout {
                visible: root.hasMedia
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 56
                    radius: 12
                    color: root.soft

                    Image {
                        anchors.fill: parent
                        sourceSize: Qt.size(112, 112)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        source: root.hasMedia ? root.player.artUrl : ""
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: root.hasMedia ? root.player.track : ""
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        color: root.ink
                        font.family: "Inter"
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.hasMedia ? root.player.artist : ""
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        color: root.dim
                        font.family: "Inter"
                        font.pixelSize: 13
                    }
                }
                Bars { running: root.playing && root.expanded; ink: root.wave }
            }

            RowLayout {
                visible: root.hasMedia && root.player.length > 0
                spacing: 8

                Text {
                    text: root.hasMedia ? root.clock(root.player.position / 1e6) : ""
                    color: root.dim
                    font.family: "Inter"
                    font.pixelSize: 11
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 8
                    radius: 4
                    color: root.soft

                    Rectangle {
                        width: root.hasMedia && root.player.length > 0
                               ? parent.width * Math.min(1, root.player.position / root.player.length) : 0
                        height: parent.height
                        radius: 4
                        color: root.dim
                    }

                    TapHandler {
                        enabled: root.hasMedia && root.player.canSeek
                        onTapped: point => root.player.position = root.player.length * point.position.x / parent.width
                    }
                }
                Text {
                    text: root.hasMedia ? "-" + root.clock((root.player.length - root.player.position) / 1e6) : ""
                    color: root.dim
                    font.family: "Inter"
                    font.pixelSize: 11
                }
            }

            Row {
                visible: root.hasMedia
                Layout.alignment: Qt.AlignHCenter
                spacing: 16

                Transport {
                    ink: root.ink; kind: "previous"; label: qsTr("Previous")
                    enabled: root.hasMedia && root.player.canGoPrevious
                    onClicked: root.player.Previous()
                }
                Transport {
                    ink: root.ink; kind: root.playing ? "pause" : "play"; label: root.playing ? qsTr("Pause") : qsTr("Play")
                    onClicked: root.player.PlayPause()
                }
                Transport {
                    ink: root.ink; kind: "next"; label: qsTr("Next")
                    enabled: root.hasMedia && root.player.canGoNext
                    onClicked: root.player.Next()
                }
            }

            RowLayout {
                visible: root.hasTimer

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Timer %1").arg(root.clock((root.timerEnd - root.now) / 1000))
                    color: root.warm
                    font.family: "Inter"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    Layout.preferredWidth: 72
                    Layout.preferredHeight: 30
                    radius: 15
                    color: root.soft
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: qsTr("Cancel timer")

                    Text {
                        anchors.centerIn: parent
                        text: qsTr("Cancel")
                        color: root.ink
                        font.family: "Inter"
                        font.pixelSize: 12
                    }
                    TapHandler { onTapped: exec.connectSource("/usr/local/bin/arcos-cc timer-stop") }
                }
            }
        }
    }
}
