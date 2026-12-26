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
    readonly property var applications: Applications.rows(DesktopEntries.applications.values, icon => iconCache.resolve(icon), exclusions.ids)
    // DesktopEntries has no ready flag. The initial empty model is ambiguous.
    property bool catalogueChanged: false
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root.catalogueChanged = true;
        }
    }
    IconCache {
        id: iconCache
        active: !root.stopping
        opened: launcherState.opened
        names: DesktopEntries.applications.values.map(entry => entry.icon || "application-x-executable")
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
    EmojiCatalogue {
        id: emojiCatalogue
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
    readonly property string fileIcon: iconCache.resolve("text-x-generic")
    readonly property string calculatorIcon: iconCache.resolve("accessories-calculator")

    FileSearch {
        id: fileSearch
        active: launcherState.opened && !root.stopping && surface.card.fileSearchEnabled
        query: surface.card.effectiveQuery
        onBusyChanged: {
            if (!busy && root.stopping)
                root.maybeQuit();
        }
    }

    FileSearch {
        id: contentSearch
        content: true
        active: root.contentSearchEnabled && launcherState.opened && !root.stopping && surface.card.fileSearchEnabled
        query: surface.card.effectiveQuery
        onBusyChanged: {
            if (!busy && root.stopping)
                root.maybeQuit();
        }
    }

    CalculatorSearch {
        id: calculator
        active: launcherState.opened && !root.stopping && surface.card.calculationEnabled
        query: surface.card.effectiveQuery
        onBusyChanged: {
            if (!busy && root.stopping)
                root.maybeQuit();
        }
    }

    ClipboardSearch {
        id: clipboard
        // Native listing is independent of background image decoding.
        active: launcherState.opened && !root.stopping && surface.card.clipboardEnabled
        query: surface.card.effectiveQuery
        onBusyChanged: {
            if (!busy && root.stopping)
                root.maybeQuit();
        }
    }

    LauncherState {
        id: launcherState
        onOpening: {
            // Switching modes can also emit opening while the window is visible.
            if (!launcherState.opened) {
                surface.boldQuery = settings.boldQuery;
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
        if (stopping || !launcherState.opened || !surface.card.fileSearchEnabled || !(SearchResults.hasCurrentFile(fileSearch, surface.card.effectiveQuery, path) || SearchResults.hasCurrentFile(contentSearch, surface.card.effectiveQuery, path)))
            return;
        launcherState.close();
        launchQueue.push({
            kind: "file",
            value: path
        });
        startNextLaunch();
    }

    function copyCalculation(value) {
        if (stopping || !surface.card.calculationEnabled || calculator.resultQuery !== surface.card.effectiveQuery || !calculator.rows.some(row => row.value === value))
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
        if (stopping || !launcherState.opened || !clipboard.active || clipboard.resultQuery !== surface.card.effectiveQuery || !clipboard.rows.some(row => row.clipboardId === entryId))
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
        launch.command = ["harmony-launcher", target.kind === "clipboard" ? "--copy-clipboard" : target.kind === "file" ? "--open-file" : "--launch-app", target.value];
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
        // Let the active Python helper finish its bounded handoff and cleanup.
        maybeQuit();
        return "stopping";
    }

    function maybeQuit() {
        if (stopping)
            Qt.callLater(root.quitIfReady);
    }

    function quitIfReady() {
        if (stopping && stopDepth === 0 && !handoffActive && !fileSearch.busy && !contentSearch.busy && !calculator.busy && !clipboard.busy && !emojiPreferences.busy && !usage.busy && !iconCache.busy && !launchError.running)
            Qt.quit();
    }

    // Keep the existing bounded UWSM/GTK handoff and ID validation in Python.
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
        anchors.top: true
        margins.top: surface.windowTop
        color: "transparent"
        implicitWidth: surface.implicitWidth
        implicitHeight: surface.windowHeight
        mask: Region {
            // Only the visible card receives input, not the reserved space.
            x: surface.card.x
            y: surface.card.y
            width: launcherState.opened ? surface.card.width : 0
            height: surface.card.searchHeight + surface.card.resultsSurface.height
        }

        HyprlandFocusGrab {
            windows: [window]
            active: launcherState.opened
            onCleared: launcherState.close()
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
            fileResults: SearchResults.combinedFiles(fileSearch, contentSearch, surface.card.effectiveQuery, root.fileIcon, name => iconCache.resolveBadge(name), Quickshell.env("HOME"))
            fileResultQuery: surface.card.effectiveQuery
            fileSearchStatus: SearchResults.fileStatus(fileSearch.status, contentSearch.status)
            fileSearchPending: fileSearch.status === "searching" || contentSearch.status === "searching"
            selectedMode: launcherState.mode
            searchFirst: root.searchFirst
            calculationResults: SearchResults.calculationRows(calculator.rows, calculator.resultQuery, root.calculatorIcon)
            calculationQuery: calculator.resultQuery
            calculationStatus: calculator.status
            clipboardResults: clipboard.rows
            clipboardPreviews: clipboard.thumbnailSources
            clipboardQuery: clipboard.resultQuery
            clipboardStatus: clipboard.status
            emojiRows: emojiCatalogue.groups
            emojiStatus: emojiCatalogue.status
            emojiChoices: emojiPreferences.choices
            emojiPreferenceError: emojiPreferences.errorText
            availableWidth: window.screen.width
            availableHeight: window.screen.height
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
