/*
 * ArcOS Sonora Lock Screen (Plasma 6 kscreenlocker greeter)
 * Matches the lock screen design using the live Sonora wallpaper configured in kscreenlockerrc.
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: lockScreenUi

    property string currentTime: ""
    property string currentDate: ""
    property string message: ""

    function updateClock() {
        const now = new Date();
        currentTime = Qt.formatTime(now, "HH:mm");
        currentDate = Qt.formatDate(now, "ddd d MMM");
    }

    function attemptUnlock() {
        message = "";
        authenticator.respond(passwordInput.text);
    }

    Timer {
        interval: 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: lockScreenUi.updateClock()
    }

    Connections {
        target: authenticator
        function onFailed(kind) {
            lockScreenUi.message = "Incorrect password — try again";
            passwordInput.text = "";
            passwordInput.forceActiveFocus();
        }
        function onInfoMessageChanged() {
            if (authenticator.infoMessage) {
                lockScreenUi.message = authenticator.infoMessage;
            }
        }
    }

    // Subtle dark gradient scrim over the Sonora wallpaper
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
            text: lockScreenUi.currentDate
            color: Qt.rgba(1, 1, 1, 0.85)
            font.family: "Inter"
            font.pixelSize: 22
            font.weight: Font.Medium
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: lockScreenUi.currentTime
            color: Qt.rgba(1, 1, 1, 0.72)
            font.family: "Inter"
            font.pixelSize: 108
            font.weight: Font.Bold
        }
    }

    // Bottom-center unlock block
    ColumnLayout {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 36
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 12

        // Circular user avatar
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            width: 82
            height: 82
            radius: 41
            color: Qt.rgba(1, 1, 1, 0.22)
            border.color: Qt.rgba(1, 1, 1, 0.35)
            border.width: 1.5
            clip: true

            Text {
                anchors.centerIn: parent
                text: (typeof kscreenlocker_userName !== "undefined" && kscreenlocker_userName.length > 0)
                    ? kscreenlocker_userName.slice(0, 1).toUpperCase()
                    : "U"
                color: "#FFFFFF"
                font.family: "Inter"
                font.pixelSize: 34
                font.weight: Font.DemiBold
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: (typeof kscreenlocker_userName !== "undefined" && kscreenlocker_userName.length > 0)
                ? kscreenlocker_userName
                : "ArcOS User"
            color: "#FFFFFF"
            font.family: "Inter"
            font.pixelSize: 20
            font.weight: Font.Medium
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8

            Rectangle {
                width: 240
                height: 36
                radius: 18
                color: Qt.rgba(1, 1, 1, 0.20)
                border.color: passwordInput.activeFocus ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(1, 1, 1, 0.28)
                border.width: 1

                QQC2.TextField {
                    id: passwordInput
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    background: null
                    echoMode: TextInput.Password
                    placeholderText: "Enter Password..."
                    placeholderTextColor: Qt.rgba(1, 1, 1, 0.65)
                    color: "#FFFFFF"
                    font.family: "Inter"
                    font.pixelSize: 13
                    focus: true

                    onAccepted: lockScreenUi.attemptUnlock()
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
                    font.family: "Inter"
                    font.pixelSize: 14
                    font.weight: Font.Medium
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: lockScreenUi.message = "Press Enter after typing your password"
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: lockScreenUi.message.length > 0 ? lockScreenUi.message : "Enter Password or Use Biometrics"
            color: lockScreenUi.message.length > 0 ? "#F28A7B" : Qt.rgba(1, 1, 1, 0.72)
            font.family: "Inter"
            font.pixelSize: 12
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 10
            spacing: 26

            Text {
                text: "☾  Sleep"
                color: Qt.rgba(1, 1, 1, 0.85)
                font.family: "Inter"
                font.pixelSize: 12
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (typeof suspendToRam === "function") suspendToRam()
                }
            }
        }
    }
}
