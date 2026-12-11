pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../authui" as Auth
import "../login" as Login
import "../login/DisplayScale.js" as DisplayScale

Scope {
    id: root

    property var activeScreen: null
    property bool passwordServiceReady: false
    // Exact connector preference, never the pointer's current output.
    property string preferredOutput: Quickshell.env("HARMONY_LOCK_OUTPUT")
    property bool releasing: false
    property bool requested: false
    readonly property var scaling: ({
            mode: "physical",
            referenceDpi: 144,
            factor: 1,
            outputs: []
        })
    property var views: []
    property int wallpaperGeneration: 0

    function diagnostic(operation, result) {
        console.info("harmony-lock " + JSON.stringify({
            operation: operation,
            result: result
        }));
    }
    function lock() {
        if (!passwordServiceReady || requested || sessionLock.locked || releasing)
            return false;
        auth.reset();
        selectOutput(true);
        wallpaperGeneration++;
        requested = true;
        acquisitionDeadline.restart();
        diagnostic("lock", "requested");
        sessionLock.locked = true;
        return true;
    }
    function lostLock() {
        if (!requested || releasing)
            return;
        requested = false;
        acquisitionDeadline.stop();
        auth.reset();
        // Do not claim success, automatically replay the request or suspend.
        console.error("harmony-lock operation=lock result=lost-or-refused session_protection=not-confirmed");
    }
    function selectOutput(fresh) {
        const screens = Quickshell.screens;
        const current = screens.find(screen => screen === root.activeScreen);
        const preferred = screens.find(screen => screen.name === root.preferredOutput);
        const fallback = screens.slice().sort((a, b) => a.name.localeCompare(b.name))[0];
        const selected = (!fresh && current) || preferred || current || fallback || null;
        if (selected !== root.activeScreen) {
            for (const view of root.views)
                view.clearDraft();
            root.activeScreen = selected;
            diagnostic("select-output", selected ? selected.name : "no-output");
        }
    }

    FileView {
        path: "/etc/pam.d/harmony-lock"
        preload: true
        printErrors: false

        onLoadFailed: {
            console.error("harmony-lock operation=preflight result=password-service-missing not_locked=true");
            Qt.quit();
        }
        onLoaded: {
            root.passwordServiceReady = true;
            preflightDeadline.stop();
            Qt.callLater(root.lock);
        }
    }
    Timer {
        id: preflightDeadline

        interval: 5000
        running: true

        onTriggered: {
            console.error("harmony-lock operation=preflight result=timeout not_locked=true");
            Qt.quit();
        }
    }
    Connections {
        function onScreensChanged() {
            root.selectOutput(false);
        }

        target: Quickshell
    }
    IpcHandler {
        // Admission only, not a secure-lock acknowledgement. There is no IPC unlock.
        function lock(): bool {
            return root.lock();
        }

        target: "lock"
    }
    Login.PowerController {
        id: power
        // Observation only: this locker never invokes request() or exposes power actions.
    }
    Controller {
        id: auth

        enabled: root.requested && sessionLock.secure && !root.releasing && root.activeScreen !== null && power.monitorReady && !power.pending
        holdMessage: !sessionLock.secure ? "Securing session…" : !root.activeScreen ? "Waiting for a display…" : power.pending ? "Authentication paused for a power transition." : "Waiting for system power monitoring…"

        onAuthenticated: {
            if (!enabled || !sessionLock.secure || !root.requested)
                return;
            root.diagnostic("unlock", "authenticated");
            root.releasing = true;
            root.requested = false;
            auth.reset();
            sessionLock.locked = false;
            // Stay resident so Wayland processes the unlock request before any
            // future process exit. A later IPC lock starts a new lifecycle.
            root.releasing = false;
        }
    }
    WlSessionLock {
        id: sessionLock

        onLockedChanged: if (!locked && !root.releasing)
            root.lostLock()
        onSecureChanged: {
            if (secure) {
                acquisitionDeadline.stop();
                root.diagnostic("lock", "secure");
            } else if (!root.releasing)
                root.lostLock();
        }

        WlSessionLockSurface {
            id: lockSurface

            readonly property bool interactive: root.activeScreen === output
            readonly property var output: screen
            property bool prepared: false
            readonly property var sizing: DisplayScale.resolve(root.scaling, output?.name || "", output?.physicalPixelDensity || 0, output?.devicePixelRatio || 1, presentation.Window.window?.devicePixelRatio || output?.devicePixelRatio || 1)

            color: "#100e0d"

            Component.onCompleted: {
                prepared = true;
                scaleReport.start();
            }
            onSizingChanged: if (prepared)
                scaleReport.restart()

            Timer {
                id: scaleReport

                interval: 100

                onTriggered: console.info("harmony-lock " + JSON.stringify({
                    operation: "content-scale",
                    output: lockSurface.output?.name || "",
                    reason: lockSurface.sizing.reason,
                    dpi: lockSurface.sizing.dpi,
                    factor: lockSurface.sizing.factor,
                    windowDpr: presentation.Window.window?.devicePixelRatio || 1
                }))
            }
            Auth.AuthStyle {
                id: appearance

                overWallpaper: true
                sizeScale: lockSurface.sizing.factor
            }
            Presentation {
                id: presentation

                anchors.fill: parent
                controller: auth
                interactive: lockSurface.interactive
                style: appearance
                wallpaperGeneration: root.wallpaperGeneration

                Component.onCompleted: {
                    root.views = root.views.concat([presentation]);
                    if (interactive)
                        Qt.callLater(focusInput);
                }
                Component.onDestruction: root.views = root.views.filter(view => view !== presentation)
            }
        }
    }
    Timer {
        id: acquisitionDeadline

        interval: 10000

        onTriggered: {
            if (!sessionLock.secure) {
                root.lostLock();
                console.error("harmony-lock operation=acquire result=timeout compositor_may_remain_locked=true");
                // Never send an unauthenticated unlock on an uncertain timeout.
                Qt.quit();
            }
        }
    }
    Timer {
        interval: 250
        repeat: true
        running: root.requested

        // 0.3.2 can miss lockedChanged on internal unlock. Observe the getter
        // too; process presence is never proof that a lock remains held.
        onTriggered: if (!sessionLock.locked)
            root.lostLock()
    }
}
