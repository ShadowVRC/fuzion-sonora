/*
 * ArcOS Sonora SDDM Login Screen (Qt 6)
 * Matches the lock/login design: large translucent top clock + date,
 * bottom circular avatar, username, pill password input, and Sleep/Restart/Shut Down row.
 * Uses the real Sonora wallpaper from theme.conf.
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import SddmComponents 2.0

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "#11131C"

    property string currentTime: ""
    property string currentDate: ""
    property string errorText: ""
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property string currentUser: userModel.lastUser || ""

    function updateClock() {
        const now = new Date();
        currentTime = Qt.formatTime(now, "HH:mm");
        currentDate = Qt.formatDate(now, "ddd d MMM");
    }

    Timer {
        interval: 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.updateClock()
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.errorText = "Incorrect password — try again";
            passwordField.text = "";
            passwordField.forceActiveFocus();
        }
        function onLoginSucceeded() {
            root.errorText = "";
        }
    }

    // Sonora wallpaper background
    Image {
        anchors.fill: parent
        source: config.background ? ("file://" + config.background) : "file:///usr/share/backgrounds/arcos-sonora/Sonora-Light.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    // Subtle dark gradient vignette for crisp clock & input readability
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.04, 0.05, 0.09, 0.35) }
            GradientStop { position: 0.45; color: Qt.rgba(0.04, 0.05, 0.09, 0.08) }
            GradientStop { position: 1.0; color: Qt.rgba(0.04, 0.05, 0.09, 0.52) }
        }
    }

    // Top-center date + large translucent clock
    ColumnLayout {
        anchors.top: parent.top
        anchors.topMargin: Math.max(64, parent.height * 0.08)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: -6

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.currentDate
            color: Qt.rgba(1, 1, 1, 0.85)
            font.family: config.font || "Inter"
            font.pixelSize: 22
            font.weight: Font.Medium
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.currentTime
            color: Qt.rgba(1, 1, 1, 0.72)
            font.family: config.font || "Inter"
            font.pixelSize: 108
            font.weight: Font.Bold
        }
    }

    // Bottom-center auth block
    ColumnLayout {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 36
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 12

        // Circular avatar
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            width: 82
            height: 82
            radius: 41
            color: Qt.rgba(1, 1, 1, 0.22)
            border.color: Qt.rgba(1, 1, 1, 0.35)
            border.width: 1.5

            Text {
                anchors.centerIn: parent
                text: (root.currentUser || "U").slice(0, 1).toUpperCase()
                color: "#FFFFFF"
                font.family: config.font || "Inter"
                font.pixelSize: 34
                font.weight: Font.DemiBold
            }
        }

        // Username
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.currentUser || "ArcOS User"
            color: "#FFFFFF"
            font.family: config.font || "Inter"
            font.pixelSize: 20
            font.weight: Font.Medium
        }

        // Pill password field + hint button
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8

            Rectangle {
                width: 240
                height: 36
                radius: 18
                color: Qt.rgba(1, 1, 1, 0.20)
                border.color: passwordField.activeFocus ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(1, 1, 1, 0.28)
                border.width: 1

                QQC2.TextField {
                    id: passwordField
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    background: null
                    echoMode: TextInput.Password
                    placeholderText: "Enter Password..."
                    placeholderTextColor: Qt.rgba(1, 1, 1, 0.65)
                    color: "#FFFFFF"
                    font.family: config.font || "Inter"
                    font.pixelSize: 13
                    focus: true

                    onAccepted: {
                        sddm.login(root.currentUser, passwordField.text, root.sessionIndex);
                    }
                }
            }

            Rectangle {
                width: 30
                height: 30
                radius: 15
                color: Qt.rgba(1, 1, 1, 0.14)
                border.color: Qt.rgba(1, 1, 1, 0.30)
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: "?"
                    color: "#FFFFFF"
                    font.family: config.font || "Inter"
                    font.pixelSize: 14
                    font.weight: Font.Medium
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.errorText = "Press Enter after typing your password"
                }
            }
        }

        // Helper / error text
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.errorText.length > 0 ? root.errorText : "Enter Password or Use Biometrics"
            color: root.errorText.length > 0 ? "#F28A7B" : Qt.rgba(1, 1, 1, 0.72)
            font.family: config.font || "Inter"
            font.pixelSize: 12
        }

        // Power controls row: Sleep, Restart, Shut Down
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 10
            spacing: 26

            Repeater {
                model: [
                    { label: "Sleep", glyph: "☾", action: "suspend" },
                    { label: "Restart", glyph: "↻", action: "reboot" },
                    { label: "Shut Down", glyph: "⏻", action: "poweroff" }
                ]
                delegate: RowLayout {
                    required property var modelData
                    spacing: 6

                    Text {
                        text: modelData.glyph
                        color: Qt.rgba(1, 1, 1, 0.85)
                        font.pixelSize: 14
                    }
                    Text {
                        text: modelData.label
                        color: Qt.rgba(1, 1, 1, 0.85)
                        font.family: config.font || "Inter"
                        font.pixelSize: 12
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (modelData.action === "suspend") sddm.suspend();
                            else if (modelData.action === "reboot") sddm.reboot();
                            else if (modelData.action === "poweroff") sddm.powerOff();
                        }
                    }
                }
            }
        }
    }
}
