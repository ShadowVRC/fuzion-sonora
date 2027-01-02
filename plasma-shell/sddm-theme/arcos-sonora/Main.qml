// Login screen at start-up: the same ArcOS lock screen. No desktop exists until SDDM accepts the password.
import QtQuick

Item {
    id: root
    width: 1920
    height: 1080

    property int userIndex: Math.max(0, userModel.lastIndex)

    Instantiator {
        id: users
        model: userModel
        delegate: QtObject {
            required property string name
            required property string realName
            required property url icon
        }
        onObjectAdded: root.refreshUser()
    }
    property var current: null
    function refreshUser() { current = users.objectAt(userIndex) || users.objectAt(0); }
    onUserIndexChanged: refreshUser()

    ArcLock {
        id: lock
        anchors.fill: parent
        focus: true
        userName: root.current ? (root.current.realName || root.current.name) : ""
        avatar: root.current ? root.current.icon : ""
        canSwitchUser: users.count > 1
        canSuspend: sddm.canSuspend
        canPower: sddm.canPowerOff
        onSwitchUser: { root.userIndex = (root.userIndex + 1) % users.count; lock.password = ""; }
        onSubmitted: password => {
            if (!root.current) return;
            lock.busy = true;
            sddm.login(root.current.name, password, sessionModel.lastIndex);
        }
        onSuspend: sddm.suspend()
        onRestart: sddm.reboot()
        onShutDown: sddm.powerOff()
    }

    // The boot screen ends on black, so the lock screen fades in from black
    Rectangle {
        anchors.fill: parent
        color: "black"
        NumberAnimation on opacity { from: 1; to: 0; duration: 600; easing.type: Easing.OutCubic }
        visible: opacity > 0
    }

    Connections {
        target: sddm
        function onLoginFailed() { lock.busy = false; lock.fail("Wrong password"); }
        function onLoginSucceeded() { lock.message = ""; }
    }
}
