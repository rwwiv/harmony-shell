import QtQuick

// Compositor events reach the resident without launching an IPC client per key.
Item {
    id: root
    required property var router
    required property var eventSource
    property bool active: false
    visible: false

    function receive(message) {
        if (!active || !message.startsWith("harmony-osd-v1|"))
            return false;
        const match = /^harmony-osd-v1\|(audio-(?:output|input)|mute-(?:output|input)|brightness(?:-set)?|keyboard(?:-read)?|media-(?:play-pause|play|pause|stop|next|previous))\|(-?\d{1,3})$/.exec(message);
        if (!match) {
            console.warn("harmony-osd: operation=native_input reason=invalid_event");
            return false;
        }
        const value = Number(match[2]);
        const reply = router.admitV1(match[1], value, "", "");
        if (reply !== "accepted") {
            console.warn("harmony-osd: operation=native_input reason=admission_failed action=" + match[1] + " value=" + value + " reply=" + reply);
            return false;
        }
        return true;
    }

    Connections {
        target: root.eventSource
        function onRawEvent(event) {
            if (event.name === "custom")
                root.receive(String(event.data));
        }
    }
}
