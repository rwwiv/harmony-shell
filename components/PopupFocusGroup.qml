pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models

// Caller supplies peers in reading order and keeps Blocked peers enabled when
// they must remain focusable. This helper never changes operation availability.
Item {
    id: root
    property list<Item> members
    property string axis: "vertical"
    property int columns: 1
    property int layoutDirection: Qt.LeftToRight
    property bool wrap: false
    property bool onlyStop: false
    property bool tabWalk: false
    property int currentIndex: 0
    property var registrations: []
    readonly property Item currentMember: currentIndex >= 0 && currentIndex < members.length ? members[currentIndex] : null
    signal navigationKey

    function available(index) {
        const member = members[index];
        return member && member.visible && member.enabled;
    }
    function synchronize() {
        for (const registration of registrations) {
            if (registration.member && !members.includes(registration.member))
                release(registration);
        }
        registrations = registrations.filter(registration => registration.member && members.includes(registration.member));
        if (!available(currentIndex))
            currentIndex = members.findIndex(member => member && member.visible && member.enabled);
        for (let i = 0; i < members.length; ++i) {
            const member = members[i];
            if (!member)
                continue;
            let registration = registrations.find(entry => entry.member === member);
            if (!registration) {
                registration = {
                    member: member,
                    tab: member.activeFocusOnTab,
                    forwarded: Array.from(member.Keys.forwardTo)
                };
                registrations.push(registration);
            }
            member.activeFocusOnTab = tabWalk || i === currentIndex;
            member.Keys.forwardTo = [root].concat(registration.forwarded);
        }
    }
    function release(registration) {
        registration.member.activeFocusOnTab = registration.tab;
        registration.member.Keys.forwardTo = registration.forwarded;
    }
    function focusMember(index, reason) {
        if (!available(index))
            return;
        members[index].forceActiveFocus(reason);
        currentIndex = index;
    }
    function step(delta, reason) {
        for (let distance = 1; distance <= members.length; ++distance) {
            let next = currentIndex + delta * distance;
            if (wrap)
                next = (next % members.length + members.length) % members.length;
            else if (next < 0 || next >= members.length)
                return;
            if (available(next)) {
                focusMember(next, reason);
                return;
            }
        }
    }
    onMembersChanged: {
        const focused = members.findIndex(member => member && member.activeFocus);
        if (focused >= 0)
            currentIndex = focused;
        synchronize();
    }
    onCurrentIndexChanged: synchronize()
    onTabWalkChanged: synchronize()
    Component.onCompleted: synchronize()
    Component.onDestruction: {
        for (const registration of registrations) {
            if (registration.member)
                release(registration);
        }
    }
    Instantiator {
        model: root.members
        delegate: Connections {
            required property Item modelData
            target: modelData
            function onActiveFocusChanged() {
                if (modelData.activeFocus)
                    root.currentIndex = root.members.indexOf(modelData);
            }
            function onVisibleChanged() {
                root.synchronize();
            }
            function onEnabledChanged() {
                root.synchronize();
            }
        }
    }
    Keys.onPressed: event => {
        event.accepted = false;
        const arrow = [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key);
        const tab = event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab;
        if (tab && !onlyStop)
            return;
        if (!arrow && !tab && event.key !== Qt.Key_Home && event.key !== Qt.Key_End)
            return;
        event.accepted = true;
        navigationKey();
        const backward = event.key === Qt.Key_Backtab || event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier);
        const reason = tab ? backward ? Qt.BacktabFocusReason : Qt.TabFocusReason : Qt.TabFocusReason;
        if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
            const end = event.key === Qt.Key_End;
            for (let i = end ? members.length - 1 : 0; i >= 0 && i < members.length; i += end ? -1 : 1) {
                if (available(i)) {
                    focusMember(i, reason);
                    return;
                }
            }
        } else if (tab) {
            step(backward ? -1 : 1, reason);
        } else if (members.length === 2 && axis !== "grid") {
            focusMember(1 - currentIndex, reason);
        } else if (axis === "grid") {
            const horizontal = event.key === Qt.Key_Left || event.key === Qt.Key_Right;
            const forward = horizontal ? (event.key === Qt.Key_Right) !== (LayoutMirroring.enabled !== (layoutDirection === Qt.RightToLeft)) : event.key === Qt.Key_Down;
            const delta = (forward ? 1 : -1) * (horizontal ? 1 : Math.max(1, columns));
            focusMember(currentIndex + delta, reason);
        } else if (axis === "vertical" && (event.key === Qt.Key_Up || event.key === Qt.Key_Down)) {
            step(event.key === Qt.Key_Down ? 1 : -1, reason);
        } else if (axis === "horizontal" && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
            step((event.key === Qt.Key_Right) !== (LayoutMirroring.enabled !== (layoutDirection === Qt.RightToLeft)) ? 1 : -1, reason);
        }
    }
}
