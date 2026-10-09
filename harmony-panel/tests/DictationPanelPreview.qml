pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import ".."
import "../components"
import "../assets/icons" as Icons
import "../Settings.js" as Settings
import "../Dictation.js" as Dictation

Rectangle {
    id: root
    required property string settingsJson
    width: 1520
    height: Math.max(collapsed.height, expanded.height, pending.height, dropdown.height) + 32
    color: "#151413"
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error("Invalid preview palette");
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
        Icons.IconStyle.heavy = parsed.snapshot.appearance.heavy;
    }
    function settingsChild(item) {
        if (item.objectName === "dictationSettings")
            return item;
        for (const child of item.children || []) {
            const found = settingsChild(child);
            if (found)
                return found;
        }
        return null;
    }
    component Example: Column {
        id: example
        required property string caption
        property bool expanded: false
        property bool pending: false
        property bool openChoices: false
        width: 360
        spacing: 12
        Controls.Label {
            text: example.caption
            color: "#e0e0e0"
            font.pixelSize: 13
        }
        QtObject {
            id: fake
            property bool settingsAvailable: true
            property var snapshot: {
                const value = Dictation.empty();
                value.available = true;
                value.settingsAvailable = true;
                value.state = "idle";
                value.configured = {
                    "whisper.model": "small.en",
                    "whisper.language": "en",
                    "audio.device": "default",
                    "output.mode": "type"
                };
                value.choices = {
                    "whisper.model": example.openChoices ? ["small.en", "small", "base.en", "medium.en"] : ["small.en", "small"],
                    "whisper.language": ["en", "auto"],
                    "audio.device": ["default", "USB microphone"],
                    "output.mode": ["type", "clipboard"]
                };
                value.pending = example.pending ? {
                    "output.mode": "clipboard"
                } : {};
                value.phase = example.pending ? "queued" : "idle";
                return value;
            }
            function select(key, value) {
            }
        }
        Item {
            width: parent.width
            height: menu.implicitHeight + 32
            PopupSurface {
                anchors.fill: parent
                radius: menu.popupRadius
            }
            AudioMenu {
                id: menu
                x: 16
                y: 16
                width: parent.width - 32
                animationsEnabled: false
                microphone: true
                available: true
                volume: 0.65
                deviceName: "USB microphone"
                devices: [
                    {
                        id: 1,
                        name: "USB microphone",
                        selected: true
                    }
                ]
                dictationController: fake
                Component.onCompleted: {
                    root.settingsChild(menu).expanded = example.expanded;
                    if (example.openChoices)
                        Qt.callLater(() => root.settingsChild(menu).fieldAt(0).selector.popup.open());
                }
            }
        }
    }
    Example {
        id: collapsed
        x: 16
        y: 16
        caption: "Dictation · collapsed"
    }
    Example {
        id: expanded
        x: 392
        y: 16
        caption: "Dictation · configured values"
        expanded: true
    }
    Example {
        id: pending
        x: 768
        y: 16
        caption: "Dictation · synthetic queued selection"
        expanded: true
        pending: true
    }
    Example {
        id: dropdown
        x: 1144
        y: 16
        caption: "Dictation · model choices open"
        expanded: true
        openChoices: true
    }
}
