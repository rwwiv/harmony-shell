import QtQuick
import Quickshell
import Quickshell.Hyprland
import "OutsidePressPolicy.js" as Policy

// One registration per logical popup group, not per native window. The Lua
// helper classifies against these explicit masks at the physical press, then
// stamps the result with this exact layout/opening revision.
Scope {
    id: root
    property bool enabled: false
    property int opening: 0
    property string role: "panel"
    property bool admitBars: true
    property var surfaces: []
    // Innermost first. Entries have surface, item, and a dismiss() callback.
    property var innerLayers: []
    readonly property string identifier: Policy.identifier(Quickshell.processId)
    property int revision: 0
    property int sequence: -1
    property bool armed: false
    property bool queued: false
    property bool registered: false
    signal acknowledged
    signal observedPress
    signal dismissed
    readonly property string layout: JSON.stringify(description())

    function surface(value) {
        const window = value.window;
        return {
            namespace: value.namespace,
            screen: window?.screen?.name || "",
            side: "only", // Older loaded compositor helpers still require this field.
            rects: (value.items || []).map(item => Policy.rect(window, item)).filter(rect => rect !== null)
        };
    }
    function description() {
        return {
            active: enabled,
            opening: opening,
            pid: Quickshell.processId,
            blockedBy: Policy.blockers(role, admitBars),
            // A running compositor may still have the previous helper loaded.
            role: role,
            bars: admitBars,
            surfaces: enabled ? surfaces.map(surface) : [],
            inner: enabled ? innerLayers.map(layer => ({
                        surface: surface(layer.surface),
                        identity: String(layer.item),
                        rect: Policy.rect(layer.surface.window, layer.item)
                    })) : []
        };
    }
    function synchronize() {
        // Invalidate immediately, before either Qt pointer delivery or socket2
        // can observe the new menu. Only the matching compositor ack rearms it.
        revision++;
        armed = false;
        if (!queued) {
            queued = true;
            Qt.callLater(publish);
        }
    }
    function publish() {
        queued = false;
        const value = JSON.parse(layout);
        if (!value.active && !registered)
            return;
        value.id = identifier;
        value.revision = revision;
        registered = value.active;
        Hyprland.dispatch("harmony_outside.update(" + Policy.lua(value) + ")");
        acknowledgment.restart();
    }
    function receive(text) {
        const event = Policy.parse(text);
        if (event?.reset) {
            if (enabled)
                synchronize();
            return;
        }
        if (!Policy.accepts(event, identifier, revision, armed, sequence))
            return;
        if (event.kind === "ack") {
            acknowledgment.stop();
            armed = enabled;
            sequence = event.sequence;
            acknowledged();
            return;
        }
        sequence = event.sequence;
        observedPress();
        const inner = event.inner ? innerLayers[event.inner - 1] : null;
        // This fence prevents the same press from descending through a menu
        // that Qt or its own action has already closed.
        synchronize();
        if (inner)
            inner.dismiss();
        else if (!event.inner)
            dismissed();
    }
    onLayoutChanged: synchronize()
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom")
                root.receive(String(event.data));
        }
    }
    Timer {
        id: acknowledgment
        interval: 2000
        onTriggered: if (root.enabled)
            console.warn("harmony-panel outside-press: compositor helper did not acknowledge registration id=" + root.identifier + " revision=" + root.revision)
    }
    Component.onDestruction: {
        if (registered) {
            const value = {
                id: identifier,
                revision: revision + 1,
                active: false
            };
            Hyprland.dispatch("harmony_outside.update(" + Policy.lua(value) + ")");
        }
    }
}
