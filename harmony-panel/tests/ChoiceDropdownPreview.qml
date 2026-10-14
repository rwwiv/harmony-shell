pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import ".." as Panel
import "../components"
import "../Settings.js" as Settings

// Offline matrix: real wrappers, inert snapshots, no service writes.
Rectangle {
    id: root
    property string settingsJson: "{}"
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error("Invalid preview palette");
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
    }
    width: 1120
    height: 720
    color: "#151413"
    function named(item, name) {
        if (item.objectName === name)
            return item;
        for (const child of item.children || []) {
            const result = named(child, name);
            if (result)
                return result;
        }
        return null;
    }
    function isolateSource(item, trigger) {
        for (const child of item.children || []) {
            if (child === trigger)
                continue;
            let ancestor = trigger.parent;
            while (ancestor && ancestor !== child)
                ancestor = ancestor.parent;
            if (ancestor)
                isolateSource(child, trigger);
            else
                child.opacity = 0;
        }
    }
    QtObject {
        id: fake
        property bool settingsAvailable: true
        property var snapshot: ({
                configured: {
                    "whisper.model": "base.en"
                },
                pending: {},
                applied: {},
                choices: {
                    "whisper.model": ["base.en", "small.en", "medium.en"]
                }
            })
        function select(key, value) {
            throw new Error("Preview must not mutate settings");
        }
    }
    Component {
        id: audio
        Panel.AudioMenu {
            width: 328
            available: true
            animationsEnabled: false
            deviceName: "Speakers"
            devices: [
                {
                    id: 1,
                    name: "Speakers",
                    selected: true
                },
                {
                    id: 2,
                    name: "Headphones",
                    selected: false
                },
                {
                    id: 3,
                    name: "HDMI",
                    selected: false
                }
            ]
        }
    }
    Component {
        id: battery
        Panel.BatteryMenu {
            width: 210
            animationsEnabled: false
            profiles: ["balanced", "power-saver", "performance"]
            activeProfile: "balanced"
        }
    }
    Component {
        id: dictation
        Panel.DictationSettings {
            width: (120 + 11.6) / 0.65
            animationsEnabled: false
            controller: fake
            expanded: true
        }
    }
    Repeater {
        model: 9
        delegate: Item {
            id: cell
            required property int index
            readonly property int kind: index % 3
            readonly property int feedbackMode: Math.floor(index / 3)
            x: 16 + kind * 368
            y: 16 + feedbackMode * 232
            width: 352
            height: 216
            clip: true
            Controls.Label {
                text: ["Audio · 328px", "Battery · 210px", "Dictation · 120px"][cell.kind] + " · " + ["selected", "hover", "keyboard"][cell.feedbackMode]
                font.pixelSize: 13
                color: "#aaaaaa"
            }
            Loader {
                id: loader
                x: 8
                sourceComponent: cell.kind === 0 ? audio : cell.kind === 1 ? battery : dictation
            }
            Timer {
                interval: 100
                running: true
                onTriggered: {
                    const menu = loader.item;
                    menu.popupHost = cell;
                    const trigger = cell.kind === 0 ? root.named(menu, "deviceButton") : cell.kind === 1 ? root.named(menu, "powerModeSelector").field : menu.fieldAt(0).selector;
                    const popup = cell.kind === 0 ? menu.deviceDropdown : cell.kind === 1 ? menu.profileDropdown : trigger.popup;
                    menu.y = 32 - trigger.mapToItem(menu, 0, 0).y;
                    root.isolateSource(menu, trigger);
                    popup.open();
                    Qt.callLater(() => {
                        const list = popup.list;
                        list.keyboardMode = cell.feedbackMode === 2;
                        list.currentIndex = cell.feedbackMode === 2 ? 1 : 0;
                        const row = list.itemAtIndex(1);
                        // Inert visual-state fixture; no native input or activation.
                        if (cell.feedbackMode === 1)
                            row.pointerMotion.hoverAmount = 1;
                        if (cell.feedbackMode === 2)
                            row.keyboardHighlighted = true;
                        console.log("CHOICE_PREVIEW", cell.index, trigger.width, popup.width, row.width);
                    });
                }
            }
        }
    }
}
