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
        const match = /^harmony-osd-v1\|(audio-output|audio-input|mute-output|mute-input)\|(-?\d{1,3})$/.exec(message);
        const value = match ? Number(match[2]) : NaN;
        if (!match || !Number.isInteger(value) || Math.abs(value) > 100 || (match[1].startsWith("mute-") && value !== 0)) {
            console.warn("harmony-osd: operation=native_input reason=invalid_event");
            return false;
        }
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
