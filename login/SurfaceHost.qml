pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../components/auth" as Auth
import "../components/auth/DisplayScale.js" as DisplayScale

Scope {
    id: root
    required property var style
    required property var controller
    property bool enabled: false
    property string preferredOutput: "external"
    property var scaling: null
    property var activeScreen: null
    property bool ready: false
    // Optional source-only controls, instantiated in the interactive window.
    // Production leaves this unset.
    property Component developmentControls: null
    property bool unifiedPrompt: false
    property bool usernameEntry: false
    property bool otherAccountAvailable: false

    function outputType(screen) {
        return /^(eDP|LVDS|DSI|DPI|SPI)(-|$)/i.test(screen.name) ? "internal" : "external";
    }
    function selectOutput() {
        if (!ready)
            return;
        const screens = Quickshell.screens;
        const current = screens.find(screen => screen.name === root.activeScreen?.name);
        const ordered = screens.slice().sort((a, b) => a.name.localeCompare(b.name));
        const preference = root.preferredOutput;
        // Existing settings may still name a connector. New settings use a display type.
        const legacy = preference === "internal" || preference === "external" ? null
            : screens.find(screen => screen.name === preference);
        const type = preference === "internal" ? "internal" : "external";
        const preferred = current && outputType(current) === type ? current
            : ordered.find(screen => outputType(screen) === type);
        const selected = legacy || preferred || current || ordered[0] || null;
        if (root.activeScreen?.name !== selected?.name) {
            root.clearViews();
            console.info("harmony-login operation=select-output output=" + JSON.stringify(selected?.name || "none"));
        }
        root.activeScreen = selected;
    }
    function clearViews() {
        if (!ready)
            return;
        for (const window of hosts.instances) {
            if (window)
                window.clearDraft();
        }
    }
    Component.onCompleted: {
        ready = true;
        if (enabled)
            selectOutput();
    }
    onEnabledChanged: {
        if (enabled)
            selectOutput();
        else
            clearViews();
    }
    Connections {
        target: Quickshell
        function onScreensChanged() {
            root.selectOutput();
        }
    }
    Connections {
        target: root.controller
        function onRequestKeyChanged() {
            root.selectOutput();
        }
    }
    Variants {
        id: hosts
        model: root.enabled ? Quickshell.screens : []
        // qmllint disable uncreatable-type
        delegate: PanelWindow {
            id: host
            required property var modelData
            readonly property bool interactive: root.enabled && root.activeScreen?.name === modelData.name
            readonly property var sizing: DisplayScale.forGreeter(root.scaling, modelData.name,
                modelData.physicalPixelDensity, modelData.devicePixelRatio, host.devicePixelRatio)
            property bool prepared: false
            onDevicePixelRatioChanged: {
                if (prepared) {
                    scene.closeMenus();
                    scaleReport.restart();
                }
            }
            onSizingChanged: {
                if (prepared) {
                    scene.closeMenus();
                    scaleReport.restart();
                }
            }
            function clearDraft() {
                scene.clearDraft();
            }
            function syncFocus() {
                if (!prepared)
                    return;
                scene.clearDraft();
                scene.closeMenus();
                if (interactive)
                    Qt.callLater(scene.focusInput);
            }
            screen: modelData
            color: root.style.background
            anchors {
                top: true
                right: true
                bottom: true
                left: true
            }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "harmony-login"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: interactive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            onInteractiveChanged: syncFocus()
            Component.onCompleted: {
                prepared = true;
                syncFocus();
                scaleReport.start();
            }
            Auth.AuthStyle {
                id: outputStyle
                light: root.style.light
                motionEnabled: root.style.motionEnabled
                markSize: root.style.markSize
                fieldWidth: root.style.fieldWidth
                sizeScale: host.sizing.factor
            }
            Timer {
                id: scaleReport
                interval: 100
                onTriggered: {
                    const message = "harmony-login operation=content-scale output=" + JSON.stringify(host.modelData.name)
                        + " reason=" + host.sizing.reason + " dpi=" + host.sizing.dpi.toFixed(2)
                        + " screen_dpr=" + host.modelData.devicePixelRatio
                        + " window_dpr=" + host.devicePixelRatio + " factor=" + host.sizing.factor.toFixed(3);
                    if (host.sizing.reason === "density-unavailable")
                        console.warn(message);
                    else
                        console.info(message);
                }
            }
            mask: Region {
                item: host.interactive ? scene : null
            }
            Auth.AuthScene {
                id: scene
                anchors.fill: parent
                style: outputStyle
                controller: root.controller
                unifiedPrompt: root.unifiedPrompt
                usernameEntry: root.usernameEntry
                otherAccountAvailable: root.otherAccountAvailable
                visible: host.interactive
            }
            Loader {
                anchors.fill: parent
                active: host.interactive && root.developmentControls !== null
                sourceComponent: root.developmentControls
            }
        }
        // qmllint enable uncreatable-type
    }
}
