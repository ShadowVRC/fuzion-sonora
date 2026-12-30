// Screen lock (Super + L, sleep, idle). kscreenlocker loads this file; unlocking happens only
// when its authenticator reports success.
import QtQuick
import org.kde.plasma.private.sessions

Item {
    id: root
    // names kscreenlocker expects
    property bool debug: false
    property string notification
    property bool viewVisible: false
    signal clearPassword()
    signal notificationRepeated()

    implicitWidth: 800
    implicitHeight: 600

    property string pending: ""

    onClearPassword: lock.password = ""

    SessionManagement { id: session }

    ArcLock {
        id: lock
        anchors.fill: parent
        focus: true
        userName: kscreenlocker_userName
        avatar: kscreenlocker_userImage.toString() === "" ? ""
              : (kscreenlocker_userImage.toString().indexOf("file:") === 0 ? kscreenlocker_userImage : "file://" + kscreenlocker_userImage)
        canSuspend: session.canSuspend
        onOpened: authenticator.startAuthenticating()
        onSubmitted: password => {
            lock.busy = true;
            root.pending = password;
            authenticator.startAuthenticating();
            authenticator.respond(password);
            giveUp.restart();
        }
        onSuspend: { lock.close(); session.suspend(); }
    }

    // keep the password check ready while the field is showing
    Timer {
        interval: 1000
        repeat: true
        running: lock.unlocking && !lock.busy && !authenticator.unlocked
        onTriggered: authenticator.startAuthenticating()
    }
    // never leave the field stuck on "Checking"
    Timer {
        id: giveUp
        interval: 10000
        onTriggered: { lock.busy = false; lock.fail("Try again"); }
    }

    Connections {
        target: authenticator
        function onSucceeded() {
            authenticator.stopAuthenticating();
            Qt.quit();
        }
        function onFailed(kind) {
            if (kind != 0) return;          // fingerprint readers report separately
            giveUp.stop();
            lock.busy = false;
            lock.fail("Wrong password");
            authenticator.startAuthenticating();
        }
    }
}
