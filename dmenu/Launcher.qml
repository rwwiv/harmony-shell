import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "components" as Shared
import "components/scheme" as Scheme
import "motion"
import "Applications.js" as Applications
import "SearchResults.js" as SearchResults

Scope {
    id: root
    // Intentional launcher exception; this singleton belongs only to this process.
    Binding {
        target: Shared.PopupStyle
        property: "roundedCorners"
        value: true
    }
    readonly property var initialRequest: JSON.parse(Quickshell.env("QS_LAUNCHER_REQUEST"))
    readonly property string privateRoot: {
        const home = Quickshell.env("HOME");
        const share = (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share").replace(/\/+$/, "") + "/harmony";
        return Quickshell.shellPath("Launcher.qml") === share + "/dmenu/Launcher.qml" ? home + "/.local/lib/harmony/dmenu" : "";
    }
    readonly property string mediaHelper: compiledHelper("harmony-launcher-media")
    readonly property string handoffHelper: compiledHelper("harmony-launcher-command")
    function compiledHelper(name) {
        return privateRoot ? privateRoot + "/" + name : Quickshell.shellPath("../build/" + name);
    }
    readonly property var applications: Applications.rows(DesktopEntries.applications.values, icon => providers.icons.resolve(icon), exclusions.ids)
    // DesktopEntries has no ready flag. The initial empty model is ambiguous.
    property bool catalogueChanged: false
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root.catalogueChanged = true;
        }
    }
    LauncherProviders {
        id: providers
        calculatorCommand: [root.handoffHelper, "--calculate", root.privateRoot ? root.privateRoot + "/calculator" : Quickshell.shellPath("calculator")]
        mediaHelper: root.mediaHelper
        query: surface.card.effectiveQuery
        filesActive: opened && !root.stopping && surface.card.fileSearchEnabled
        contentActive: filesActive && root.contentSearchEnabled
        calculatorActive: opened && !root.stopping && surface.card.calculationEnabled
        clipboardActive: opened && !root.stopping && surface.card.clipboardEnabled
        iconsActive: !root.stopping
        opened: launcherState.opened
        iconNames: DesktopEntries.applications.values.map(entry => entry.icon || "application-x-executable")
        initialLooseIcons: root.initialRequest.looseIcons || {}
        onBusyChanged: {
            if (!busy && root.stopping)
                root.maybeQuit();
        }
    }
    LauncherExclusions {
        id: exclusions
    }
    LauncherSettings {
        id: settings
    }
    ApplicationUsage {
        id: usage
        onBusyChanged: if (!busy && root.stopping)
            root.maybeQuit()
    }
    EmojiPreferences {
        id: emojiPreferences
        onBusyChanged: if (!busy && root.stopping)
            root.maybeQuit()
        onSaveFailed: {
            launchError.command = ["notify-send", "--app-name=Harmony Launcher", "--urgency=normal", "Emoji variant not saved", "The emoji was copied, but its preferred variant could not be saved. Check Harmony launcher logs."];
            launchError.running = true;
        }
    }
    property var launchQueue: []
    property bool handoffActive: false
    property bool stopping: false
    property int stopDepth: 0
    property bool searchFirst: true
    property bool animationsEnabled: MotionPreference.animationsEnabled
    property bool slideSelection: false
    property bool contentSearchEnabled: true
    readonly property bool scrollTrace: Quickshell.env("QS_SCROLL_TRACE") === "1"
    Component.onCompleted: {
        if (scrollTrace)
            console.warn("harmony-scroll enabled");
    }
    readonly property string fileIcon: providers.icons.resolve("text-x-generic")
    readonly property string calculatorIcon: providers.icons.resolve("accessories-calculator")

    LauncherState {
        id: launcherState
        onOpening: {
            // Switching modes can also emit opening while the window is visible.
            if (!launcherState.opened) {
                surface.fontFamily = settings.fontFamily;
                surface.monospaceFontFamily = settings.monospaceFontFamily;
            }
            // A slow handoff or a late state load must not move an open list.
            surface.card.applicationUsage = usage.counts;
            surface.card.resetForOpen();
        }
        onOpenedChanged: {
            if (!opened)
                surface.card.stopScrolling();
        }
    }

    IpcHandler {
        target: "launcher"
        function ping(): string {
            return "ready";
        }
        function isOpen(): bool {
            return launcherState.opened;
        }
        function setSelectionMotion(mode: string): string {
            if (root.stopping)
                return "stopping";
            if (mode !== "snap" && mode !== "slide")
                return "invalid selection motion";
            root.slideSelection = mode === "slide";
            return mode;
        }
        function toggle(options: string): string {
            if (root.stopping)
                return "stopping";
            return launcherState.toggle(options);
        }
        function quit(): string {
            return root.stop();
        }
    }

    function chooseApplication(desktopId) {
        if (stopping)
            return;
        if (!applications.some(application => application.desktopId === desktopId)) {
            console.error("harmony-launcher: selected desktop entry is no longer available:", desktopId);
            return;
        }
        launcherState.close();
        launchQueue.push({
            kind: "app",
            value: desktopId
        });
        startNextLaunch();
    }

    function chooseFile(path) {
        if (stopping || !launcherState.opened || !surface.card.fileSearchEnabled || !(SearchResults.hasCurrentFile(providers.files, surface.card.effectiveQuery, path) || SearchResults.hasCurrentFile(providers.content, surface.card.effectiveQuery, path)))
            return;
        launcherState.close();
        launchQueue.push({
            kind: "file",
            value: path
        });
        startNextLaunch();
    }

    function copyCalculation(value) {
        if (stopping || !surface.card.calculationEnabled || providers.calculator.resultQuery !== surface.card.effectiveQuery || !providers.calculator.rows.some(row => row.value === value))
            return;
        Quickshell.clipboardText = value;
        launcherState.close();
    }

    function copyEmoji(value, base) {
        if (stopping || !launcherState.opened || !surface.card.emojiEnabled)
            return;
        const row = surface.card.results.find(row => row.kind === "emoji" && (base === undefined || row.value === base) && (row.variants || [row]).some(variant => variant.value === value));
        if (!row)
            return;
        Quickshell.clipboardText = value;
        if (base !== undefined)
            emojiPreferences.remember(row.value, value);
        launcherState.close();
    }

    function copyClipboard(entryId) {
        if (stopping || !launcherState.opened || !providers.clipboard.active || providers.clipboard.resultQuery !== surface.card.effectiveQuery || !providers.clipboard.rows.some(row => row.clipboardId === entryId))
            return;
        launcherState.close();
        launchQueue.push({
            kind: "clipboard",
            value: entryId
        });
        startNextLaunch();
    }

    function startNextLaunch() {
        if (stopping || handoffActive || launchQueue.length === 0)
            return;
        handoffActive = true;
        const target = launchQueue.shift();
        launch.desktopId = target.value;
        launch.targetKind = target.kind;
        launch.startedSuccessfully = false;
        launch.command = [root.handoffHelper, ...(Quickshell.env("HARMONY_UWSM_ACTIVE") === "1" ? ["--uwsm"] : []),
            target.kind === "clipboard" ? "--copy-clipboard" : target.kind === "file" ? "--open-file" : "--launch-app", target.value];
        launch.running = true;
    }

    function finishLaunch() {
        if (!handoffActive)
            return;
        if (!launch.startedSuccessfully) {
            console.error("harmony-launcher: launch helper failed to start:", launch.desktopId);
            notifyLaunchError(true);
        }
        handoffActive = false;
        if (stopping)
            maybeQuit();
        else
            startNextLaunch();
    }

    function notifyLaunchError(helperDidNotStart) {
        if (launch.targetKind === "clipboard") {
            launchError.command = ["notify-send", "--app-name=Harmony Launcher", "--urgency=normal", "Clipboard copy not confirmed", "The clipboard helper failed or timed out. Check Harmony launcher logs."];
            launchError.running = true;
            return;
        }
        const file = launch.targetKind === "file";
        launchError.command = ["notify-send", "--app-name=Harmony Launcher", "--urgency=normal", helperDidNotStart ? "Could not start launch helper" : file ? "File open not confirmed" : "Application launch not confirmed", helperDidNotStart ? "Check Harmony launcher logs." : "The handoff failed or timed out. " + (file ? "The file may still open" : "The application may have started") + "; check before trying again. See Harmony launcher logs."];
        launchError.running = true;
    }

    function stop(): string {
        // Cancellation callbacks can re-enter the event loop before this reply.
        stopDepth++;
        try {
            stopping = true;
            launcherState.close();
            if (launchQueue.length)
                console.warn("harmony-launcher: cancelling queued launches during shutdown:", launchQueue.length);
            launchQueue = [];
        } finally {
            stopDepth--;
        }
        // Let the active helper finish its bounded handoff and cleanup.
        maybeQuit();
        return "stopping";
    }

    function maybeQuit() {
        if (stopping)
            Qt.callLater(root.quitIfReady);
    }

    function quitIfReady() {
        if (stopping && stopDepth === 0 && !handoffActive && !providers.busy && !emojiPreferences.busy && !usage.busy && !launchError.running)
            Qt.quit();
    }

    // The private helper owns the bounded UWSM/GTK handoff and ID validation.
    Process {
        id: launch
        property string desktopId: ""
        property string targetKind: "app"
        property bool startedSuccessfully: false
        onStarted: startedSuccessfully = true
        onRunningChanged: {
            if (!running)
                Qt.callLater(root.finishLaunch);
        }
        stdout: SplitParser {
            onRead: data => console.log("harmony-launcher: launch:", data)
        }
        stderr: SplitParser {
            onRead: data => console.warn("harmony-launcher: launch:", data)
        }
        // Installed Quickshell metadata omits QProcess::ExitStatus's enum type.
        // Keep checking crash status as well as the numeric exit code.
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 || exitStatus !== 0) {
                console.error("harmony-launcher: launch handoff not confirmed:", desktopId, "exitCode:", exitCode, "exitStatus:", exitStatus);
                root.notifyLaunchError(false);
            } else if (targetKind === "app")
                usage.record(desktopId);
        }
        // qmllint enable signal-handler-parameters
    }

    Process {
        id: launchError
        stderr: SplitParser {
            onRead: line => console.warn("harmony-launcher notification:", line)
        }
        // Same missing QProcess::ExitStatus metadata as the launch helper above.
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            if (exitCode !== 0)
                console.error("harmony-launcher: launch error notification failed:", exitCode);
        }
        // qmllint enable signal-handler-parameters
        onRunningChanged: {
            if (!running)
                root.maybeQuit();
        }
    }

    // Quickshell substitutes a creatable platform-specific panel at runtime.
    // qmllint disable uncreatable-type
    PanelWindow {
        id: window
        visible: launcherState.opened
        WlrLayershell.namespace: "harmony-launcher"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: launcherState.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        // Let the compositor choose the output and configure the full height
        // before drawing. A screen-derived layer margin can move after mapping.
        anchors.top: true
        anchors.bottom: true
        color: "transparent"
        implicitWidth: surface.implicitWidth
        mask: Region {
            // Only the visible card receives input, not the reserved space.
            x: surface.card.x
            y: surface.y + surface.card.y
            width: launcherState.opened ? surface.card.width : 0
            height: surface.card.searchHeight + surface.card.resultsSurface.height
        }

        HyprlandFocusGrab {
            windows: [window]
            active: settings.compositor === "hyprland" && launcherState.opened
            onCleared: if (settings.compositor === "hyprland")
                launcherState.close()
        }

        LauncherSurface {
            id: surface
            opened: launcherState.opened
            animationsEnabled: root.animationsEnabled
            slideSelection: root.slideSelection
            scrollTrace: root.scrollTrace
            palette: root.initialRequest.palette
            lightScheme: Scheme.ColorScheme.light
            applications: root.applications
            applicationsObserved: root.catalogueChanged || DesktopEntries.applications.values.length > 0
            fileResults: SearchResults.combinedFiles(providers.files, providers.content, surface.card.effectiveQuery, root.fileIcon, name => providers.icons.resolveBadge(name), Quickshell.env("HOME"))
            fileResultQuery: surface.card.effectiveQuery
            fileSearchStatus: SearchResults.fileStatus(providers.files.status, providers.content.status)
            fileSearchPending: providers.files.status === "searching" || providers.content.status === "searching"
            selectedMode: launcherState.mode
            searchFirst: root.searchFirst
            calculationResults: SearchResults.calculationRows(providers.calculator.rows, providers.calculator.resultQuery, root.calculatorIcon)
            calculationQuery: providers.calculator.resultQuery
            calculationStatus: providers.calculator.status
            clipboardResults: providers.clipboard.rows
            clipboardPreviews: providers.clipboard.thumbnailSources
            clipboardQuery: providers.clipboard.resultQuery
            clipboardStatus: providers.clipboard.status
            emojiRows: providers.emoji.groups
            emojiStatus: providers.emoji.status
            emojiChoices: emojiPreferences.choices
            emojiPreferenceError: emojiPreferences.errorText
            availableWidth: window.screen.width
            availableHeight: window.contentItem.height
            onAppChosen: desktopId => root.chooseApplication(desktopId)
            onFileChosen: path => root.chooseFile(path)
            onCalculationChosen: value => root.copyCalculation(value)
            onClipboardChosen: entryId => root.copyClipboard(entryId)
            onEmojiChosen: value => root.copyEmoji(value)
            onEmojiVariantChosen: (base, value) => root.copyEmoji(value, base)
            onGlobalModeRequested: launcherState.mode = "auto"
            onCancelled: launcherState.close()
        }
    }
    // qmllint enable uncreatable-type
}
