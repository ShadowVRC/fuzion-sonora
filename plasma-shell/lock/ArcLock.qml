// The ArcOS lock screen, shared by the login screen (at start-up) and the screen lock.
// It only draws and collects the password. Whoever uses it decides whether that unlocks anything.
import QtQuick

FocusScope {
    id: root

    property url wallpaper: "file:///usr/share/backgrounds/arcos-sonora/Sonora-Light.png"
    property string userName: ""
    property url avatar
    property bool busy: false
    property bool canSwitchUser: false
    property bool canSuspend: false
    property bool canPower: false
    property string message: ""

    property bool unlocking: false      // false: clock only. true: picture and password field
    property alias password: field.text

    signal opened()
    signal submitted(string password)
    signal switchUser()
    signal suspend()
    signal restart()
    signal shutDown()

    readonly property string initial: userName.length > 0 ? userName.charAt(0).toUpperCase() : "?"
    readonly property real unit: height / 1080

    function open(typed) {
        if (!unlocking) {
            unlocking = true;
            message = "";
            field.text = typed || "";
            opened();
        }
        field.forceActiveFocus();
    }
    function close() {
        unlocking = false;
        field.text = "";
        message = "";
        keys.forceActiveFocus();
    }
    function fail(text) {
        field.text = "";
        message = text;
        shake.restart();
        field.forceActiveFocus();
    }
    function send() {
        if (!busy && field.text.length > 0) {
            message = "";
            submitted(field.text);
        }
    }

    Rectangle { anchors.fill: parent; color: "#1b1d2a" }   // opaque even if the picture is missing
    Image {
        anchors.fill: parent
        source: root.wallpaper
        fillMode: Image.PreserveAspectCrop
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            const modifiers = [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_CapsLock, Qt.Key_Escape];
            if (modifiers.indexOf(event.key) >= 0) return;
            root.open(event.text > " " ? event.text : "");   // typing straight away loses nothing
            event.accepted = true;
        }
    }
    MouseArea {
        anchors.fill: parent
        onClicked: root.open("")
    }

    Timer { id: clock; interval: 1000; running: true; repeat: true; property date now: new Date(); onTriggered: now = new Date() }
    Timer {   // back to the clock if nothing is typed
        interval: 30000
        running: root.unlocking && field.text.length === 0 && !root.busy
        onTriggered: root.close()
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height * 0.113 - height / 2
        text: clock.now.toLocaleDateString(Qt.locale(), "dddd, d MMMM")
        color: "#f4f5f8"
        font.family: "Inter"
        font.pixelSize: Math.round(root.height * 0.037)
        font.weight: Font.Medium
        style: Text.Raised
        styleColor: "#30000000"
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height * 0.247 - height / 2
        text: Qt.formatTime(clock.now, "HH:mm")
        color: "#f4f5f8"
        font.family: "Inter"
        font.pixelSize: Math.round(root.height * 0.232)
        font.weight: Font.DemiBold
        font.letterSpacing: -root.unit * 4
        style: Text.Raised
        styleColor: "#24000000"
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height * 0.948 - height / 2
        text: "Press any key to unlock"
        color: "#f4f5f8"
        font.family: "Inter"
        font.pixelSize: Math.round(root.height * 0.025)
        style: Text.Raised
        styleColor: "#60000000"
        opacity: root.unlocking ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    Column {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height * 0.43 + (root.unlocking ? 0 : root.unit * 16)
        spacing: root.unit * 22
        opacity: root.unlocking ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        Canvas {   // the picture, cut to a circle
            id: face
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(root.unit * 160)
            height: width
            property url source: root.avatar
            property string initial: root.initial
            onSourceChanged: { if (source.toString()) loadImage(source); requestPaint(); }
            onInitialChanged: requestPaint()
            onImageLoaded: requestPaint()
            onWidthChanged: requestPaint()
            Component.onCompleted: if (source.toString()) loadImage(source)
            onPaint: {
                const c = getContext("2d"), r = width / 2;
                c.reset();
                c.save();
                c.beginPath();
                c.arc(r, r, r - 1, 0, Math.PI * 2);
                c.clip();
                if (source.toString() && isImageLoaded(source)) {
                    c.drawImage(source, 0, 0, width, height);
                } else {
                    c.fillStyle = "#f28a7b";
                    c.fillRect(0, 0, width, height);
                    c.fillStyle = "#ffffff";
                    c.font = "600 " + Math.round(r) + "px Inter";
                    c.textAlign = "center";
                    c.textBaseline = "middle";
                    c.fillText(initial, r, r + r * 0.04);
                }
                c.restore();
                c.strokeStyle = "rgba(255,255,255,0.7)";
                c.lineWidth = 2;
                c.beginPath();
                c.arc(r, r, r - 1, 0, Math.PI * 2);
                c.stroke();
            }
            MouseArea { anchors.fill: parent; enabled: root.canSwitchUser; onClicked: root.switchUser() }
        }

        Text {   // only needed when the computer has more than one account
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.canSwitchUser
            text: root.userName + "  \u00b7  click the picture to switch"
            color: "white"
            font.family: "Inter"
            font.pixelSize: Math.round(root.unit * 16)
            style: Text.Raised
            styleColor: "#80000000"
        }

        Rectangle {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(root.unit * 320)
            height: Math.round(root.unit * 50)
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.24)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, field.activeFocus ? 0.7 : 0.35)
            transform: Translate { id: nudge }

            TextInput {
                id: field
                anchors.fill: parent
                anchors.leftMargin: parent.height / 2
                anchors.rightMargin: parent.height / 2
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignHCenter
                echoMode: TextInput.Password
                clip: true
                readOnly: root.busy
                color: "white"
                selectionColor: "#f28a7b"
                font.pixelSize: Math.round(root.unit * 18)
                Keys.onReturnPressed: root.send()
                Keys.onEnterPressed: root.send()
                Keys.onEscapePressed: root.close()
            }
            Text {
                anchors.centerIn: parent
                visible: field.text.length === 0
                text: root.busy ? "Checking\u2026" : "Password"
                color: Qt.rgba(1, 1, 1, 0.8)
                font.family: "Inter"
                font.pixelSize: Math.round(root.unit * 17)
            }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: nudge; property: "x"; to: -10; duration: 50 }
                NumberAnimation { target: nudge; property: "x"; to: 10; duration: 80 }
                NumberAnimation { target: nudge; property: "x"; to: -6; duration: 60 }
                NumberAnimation { target: nudge; property: "x"; to: 0; duration: 50 }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            height: root.unit * 20
            text: root.message
            color: "white"
            font.family: "Inter"
            font.pixelSize: Math.round(root.unit * 16)
            style: Text.Raised
            styleColor: "#90000000"
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.height * 0.035
        spacing: root.unit * 36
        visible: root.unlocking

        component PowerButton: Text {
            signal clicked()
            color: "white"
            font.family: "Inter"
            font.pixelSize: Math.round(root.unit * 17)
            style: Text.Raised
            styleColor: "#90000000"
            opacity: hover.hovered ? 1 : 0.85
            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler { margin: 8; onTapped: parent.clicked() }
        }
        PowerButton { text: "Sleep"; visible: root.canSuspend; onClicked: root.suspend() }
        PowerButton { text: "Restart"; visible: root.canPower; onClicked: root.restart() }
        PowerButton { text: "Shut Down"; visible: root.canPower; onClicked: root.shutDown() }
    }

    Component.onCompleted: keys.forceActiveFocus()
}
