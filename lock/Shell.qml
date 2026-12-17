pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../components/auth" as Auth
import "../components/auth/DisplayScale.js" as DisplayScale

Scope {
    id: root

    property var activeScreen: null
    property bool entranceCovered: false
    property bool passwordServiceReady: false
    property bool startupComplete: false
    property string startupRequest
    property bool releasing: false
    property bool preparingWallpaper: false
    property bool requested: false
    property bool mayRetire: true
    property bool retiring: false
    readonly property var scaling: ({
            mode: "physical",
            referenceDpi: 144,
            factor: 1,
            outputs: []
        })
    property var views: []
    property int wallpaperGeneration: 0
    property url wallpaperSource

    function diagnostic(operation, result) {
        console.info("harmony-lock " + JSON.stringify({
            operation: operation,
            result: result
        }));
    }
    function lock(immediate = false) {
        if (!startupComplete || requested || sessionLock.locked || releasing || retiring)
            return false;
        if (preparingWallpaper) {
            if (!immediate)
                return false;
            entrance.clear();
            requestSessionLock();
            return true;
        }
        auth.reset();
        entranceCovered = false;
        selectOutput();
        wallpaperSource = Qt.resolvedUrl("file:" + Quickshell.env("HOME") + "/.config/wallpaper").toString() + "?lock=" + (++wallpaperGeneration);
        if (!immediate) {
            preparingWallpaper = true;
            wallpaperDeadline.restart();
            wallpaperPreload.source = wallpaperSource;
        } else {
            requestSessionLock();
        }
        return true;
    }
    function requestSessionLock() {
        wallpaperDeadline.stop();
        mayRetire = false;
        requested = true;
        preparingWallpaper = false;
        acquisitionDeadline.restart();
        diagnostic("lock", "requested");
        sessionLock.locked = true;
    }
    function skipEntrance(reason) {
        if (!preparingWallpaper)
            return;
        if (entrance.active) {
            diagnostic("entrance-fade", reason);
            entrance.clear();
        }
        requestSessionLock();
    }
    function clearWallpaper() {
        wallpaperSource = "";
        wallpaperPreload.source = "";
    }
    function lostLock() {
        if (!requested || releasing)
            return;
        requested = false;
        acquisitionDeadline.stop();
        entrance.clear();
        clearWallpaper();
        auth.reset();
        // Do not claim success, automatically replay the request or suspend.
        console.error("harmony-lock operation=lock result=lost-or-refused session_protection=not-confirmed");
    }
    function selectOutput() {
        const screens = Quickshell.screens;
        const current = screens.find(screen => screen === root.activeScreen);
        const selected = current || screens.slice().sort((a, b) => a.name.localeCompare(b.name))[0] || null;
        if (selected !== root.activeScreen) {
            for (const view of root.views)
                view.clearDraft();
            root.activeScreen = selected;
            diagnostic("select-output", selected ? selected.name : "no-output");
        }
    }
    function failPreflight(result) {
        preflightDeadline.stop();
        console.error("harmony-lock operation=preflight result=" + result + " not_locked=true");
        Qt.exit(2);
    }
    function completeStartup() {
        if (!preflightDeadline.running || !passwordServiceReady || !startupRequest)
            return;
        preflightDeadline.stop();
        startupComplete = true;
        if (!lock(startupRequest === "harmony-lock:lockImmediately\n"))
            failPreflight("startup-request-refused");
    }

    WallpaperImage {
        id: wallpaperPreload

        onStatusChanged: {
            if (!root.preparingWallpaper)
                return;
            if (status === Image.Ready) {
                root.diagnostic("wallpaper-preload", "ready");
                if (Quickshell.screens.length > 0)
                    entrance.begin(Quickshell.screens);
                else
                    root.requestSessionLock();
            } else if (status === Image.Error) {
                root.diagnostic("wallpaper-preload", "unavailable");
                root.clearWallpaper();
                root.requestSessionLock();
            }
        }
    }
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
        enabled: root.preparingWallpaper || root.requested
    }
    Entrance {
        id: entrance

        wallpaperSource: root.wallpaperSource
        clockDate: clock.date
        activeScreen: root.activeScreen
        scaling: root.scaling
        onCovered: {
            if (root.preparingWallpaper) {
                root.entranceCovered = true;
                root.diagnostic("entrance-fade", "covered");
                root.requestSessionLock();
            }
        }
        onFailed: root.skipEntrance("render-failed")
    }
    Timer {
        id: wallpaperDeadline
        interval: 2000
        onTriggered: {
            if (!entrance.active)
                root.diagnostic("wallpaper-preload", "timeout");
            root.skipEntrance("timeout");
        }
    }
    FileView {
        // The launcher passes one private, unlinked regular file on stdin.
        path: "/proc/self/fd/0"
        preload: true
        printErrors: false

        onLoadFailed: root.failPreflight("startup-request-unavailable")
        onLoaded: {
            const request = text();
            if (request !== "harmony-lock:lock\n" && request !== "harmony-lock:lockImmediately\n") {
                root.failPreflight("startup-request-invalid");
                return;
            }
            root.startupRequest = request;
            Qt.callLater(root.completeStartup);
        }
    }
    FileView {
        path: "/etc/pam.d/harmony-lock"
        preload: true
        printErrors: false

        onLoadFailed: root.failPreflight("password-service-missing")
        onLoaded: {
            root.passwordServiceReady = true;
            Qt.callLater(root.completeStartup);
        }
    }
    Timer {
        id: preflightDeadline

        interval: 5000
        running: true

        onTriggered: root.failPreflight("timeout")
    }
    Connections {
        function onScreensChanged() {
            root.selectOutput();
            if (entrance.active)
                root.skipEntrance("outputs-changed");
        }

        target: Quickshell
    }
    IpcHandler {
        // Admission only, not a secure-lock acknowledgement. There is no IPC unlock.
        function lock(): bool {
            return root.lock();
        }
        function lockImmediately(): bool {
            return root.lock(true);
        }
        function retire(): bool {
            // A lost lock is not proof that the compositor is unlocked.
            if (!root.startupComplete || !root.mayRetire || root.preparingWallpaper || root.requested || root.releasing
                || root.retiring || sessionLock.locked || sessionLock.secure || auth.fingerprintStopping)
                return false;
            root.retiring = true;
            root.diagnostic("restart", "retiring-idle-resident");
            Qt.callLater(Qt.quit);
            return true;
        }

        target: "lock"
    }
    Auth.PowerController {
        id: power
        // Observation only: this locker never invokes request() or exposes power actions.
    }
    Controller {
        id: auth

        authenticationState: {
            if (!root.requested || !sessionLock.secure || root.releasing)
                return "withdrawn";
            if (power.authenticationState === "suspended")
                return "suspended";
            return root.activeScreen !== null ? power.authenticationState : "withdrawn";
        }
        holdMessage: !sessionLock.secure ? "Securing session…" : !root.activeScreen ? "Waiting for a display…" : power.pending ? "Authentication paused for a power transition." : "Waiting for system power monitoring…"

        onAuthenticated: {
            if (!enabled || !sessionLock.secure || !root.requested)
                return;
            root.diagnostic("unlock", "authenticated");
            root.releasing = true;
            root.requested = false;
            auth.reset();
            sessionLock.locked = false;
            root.clearWallpaper();
            // Stay resident so Wayland processes the unlock request before any
            // future process exit. A later IPC lock starts a new lifecycle.
            root.releasing = false;
            root.mayRetire = true;
        }
    }
    WlSessionLock {
        id: sessionLock

        onLockedChanged: if (!locked && !root.releasing)
            root.lostLock()
        onSecureChanged: {
            if (secure) {
                acquisitionDeadline.stop();
                entrance.clear();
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
                interactive: lockSurface.interactive && sessionLock.secure
                // The compositor presents a lock frame before reporting secure.
                // Keep the same paint on that first frame and until auth starts.
                showHandoffPrompt: lockSurface.interactive && root.entranceCovered
                    && auth.initialPromptPending && (!sessionLock.secure || auth.enabled)
                style: appearance
                clockDate: clock.date
                wallpaperSource: root.wallpaperSource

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
