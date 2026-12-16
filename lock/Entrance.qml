pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

Scope {
    id: root

    required property url wallpaperSource
    required property date clockDate
    required property var activeScreen
    required property var scaling
    property var screens: []
    property var readyScreens: []
    property var coveredScreens: []
    property real amount: 0
    property bool complete: false
    readonly property bool active: screens.length > 0

    signal covered
    signal failed

    function begin(outputs) {
        screens = outputs.slice();
    }

    function clear() {
        screens = [];
        fade.stop();
        amount = 0;
        readyScreens = [];
        coveredScreens = [];
        complete = false;
    }

    function frameSubmitted(name, fullyCovered) {
        if (!screens.some(screen => screen.name === name))
            return;
        if (!fullyCovered && !readyScreens.includes(name)) {
            readyScreens = readyScreens.concat([name]);
            if (readyScreens.length === screens.length)
                fade.start();
        } else if (fullyCovered && !coveredScreens.includes(name)) {
            coveredScreens = coveredScreens.concat([name]);
            if (coveredScreens.length === screens.length)
                covered();
        }
    }

    NumberAnimation {
        id: fade
        target: root
        property: "amount"
        from: 0
        to: 1
        duration: 260
        easing.type: Easing.OutQuad
        onFinished: root.complete = true
    }
    Variants {
        model: root.screens

        EntranceSurface {
            required property var modelData
            output: modelData
            wallpaperSource: root.wallpaperSource
            clockDate: root.clockDate
            showPrompt: modelData === root.activeScreen
            scaling: root.scaling
            amount: root.amount
            complete: root.complete

            onFrameSubmitted: fullyCovered => root.frameSubmitted(modelData.name, fullyCovered)
            onFailed: root.failed()
        }
    }
}
