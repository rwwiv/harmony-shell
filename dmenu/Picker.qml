pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Effects
import QtQuick.Shapes
import "components" as Shared
import "components/PanelStyle.js" as SharedStyle
import "Filter.js" as Filter
import "SearchResults.js" as SearchResults
import "SearchMode.js" as SearchMode
import "Emoji.js" as Emoji

Rectangle {
    id: root
    required property var request
    property real listHeightLimit: request.maxHeight
    property var applications: []
    property bool applicationsObserved: true
    property var applicationUsage: null
    property var fileResults: []
    property string fileResultQuery: ""
    property string fileSearchStatus: "idle"
    property bool fileSearchPending: fileSearchStatus === "searching"
    property string selectedMode: "auto"
    property string activatedMode: ""
    onSelectedModeChanged: activatedMode = ""
    property var calculationResults: []
    property string calculationQuery: ""
    property string calculationStatus: "idle"
    property var clipboardResults: []
    property var clipboardPreviews: ({})
    property string clipboardQuery: ""
    property string clipboardStatus: "idle"
    property var emojiRows: []
    property string emojiStatus: "idle"
    property var emojiChoices: ({})
    property string emojiPreferenceError: ""
    readonly property bool appsMode: request.apps === true
    readonly property string prompt: appsMode ? qsTr("Search") : (request.prompt ?? "")
    property bool searchFirst: false
    readonly property var modeSuggestions: appsMode ? SearchMode.suggestions(search.text) : []
    readonly property bool suggestingModes: modeSuggestions.length > 0
    readonly property bool searchIdle: searchFirst && appsMode && (activatedMode || selectedMode) === "auto" && route.mode === "mixed" && !route.prefixed && effectiveQuery.trim().length === 0
    readonly property var route: SearchMode.resolve(search.text, activatedMode || selectedMode)
    readonly property string effectiveQuery: route.query
    readonly property bool fileSearchEnabled: appsMode && !suggestingModes && !searchIdle && route.files
    readonly property bool calculationEnabled: appsMode && !suggestingModes && !searchIdle && route.calculator
    readonly property bool clipboardEnabled: appsMode && !suggestingModes && route.clipboard
    readonly property bool emojiEnabled: appsMode && !suggestingModes && route.emoji
    readonly property var modeInfo: SearchMode.modes().find(row => row.mode === (activatedMode || selectedMode))
    readonly property string providerStatus: emojiEnabled ? emojiStatus : clipboardEnabled ? clipboardStatus : calculationEnabled ? calculationStatus : fileSearchEnabled ? fileSearchStatus : "idle"
    readonly property bool providerError: ["unavailable", "timeout", "error"].includes(providerStatus) || (emojiEnabled && emojiPreferenceError.length > 0)
    readonly property bool searchingFiles: fileSearchEnabled && providerStatus === "searching"
    readonly property string providerMessage: {
        if (emojiEnabled)
            return emojiStatus === "error" ? "Emoji catalogue unavailable" : emojiPreferenceError;
        if (!providerError)
            return "";
        if (providerStatus === "unavailable")
            return calculationEnabled ? "Calculator unavailable · check Numbat" : clipboardEnabled ? "Clipboard unavailable" : "File search unavailable · start LocalSearch";
        const operation = calculationEnabled ? "Calculation" : clipboardEnabled ? "Clipboard search" : "File search";
        return operation + (providerStatus === "timeout" ? " timed out" : " failed");
    }
    readonly property bool contentPending: {
        if (!appsMode || searchIdle || suggestingModes)
            return false;
        if (route.apps && !applicationsObserved)
            return true;
        if (fileSearchEnabled)
            return fileSearchPending || (fileSearchStatus === "idle" && effectiveQuery.length >= 2);
        if (emojiEnabled || clipboardEnabled || (calculationEnabled && effectiveQuery.length))
            return providerStatus === "idle" || providerStatus === "searching";
        return false;
    }
    // A replacement query can stay pending throughout both providers' debounces.
    // Key the delay to the search, not each individual provider transition.
    readonly property string waitingFor: visible && enabled && contentPending && !results.length && !providerError && !searchingFiles
        ? route.mode + ":" + effectiveQuery : ""
    property bool waitingMarked: false
    onWaitingForChanged: {
        waitingMarked = false;
        if (waitingFor)
            waitingDelay.restart();
        else
            waitingDelay.stop();
    }
    Timer {
        id: waitingDelay
        interval: 1000
        onTriggered: root.waitingMarked = true
    }
    readonly property string emptyMessage: {
        if (searchIdle || results.length)
            return "";
        if (providerError)
            return providerMessage;
        if (searchingFiles)
            return qsTr("Searching files…");
        if (contentPending)
            return "";
        if (calculationEnabled && calculationStatus !== "ok")
            return calculationStatus === "invalid" ? "Enter a valid expression" : "Enter an expression";
        if (fileSearchEnabled && fileSearchStatus === "idle")
            return "Type at least two characters to search files";
        if (appsMode && route.mode === "apps" && !applications.length)
            return "No applications";
        return "No results";
    }
    readonly property var results: {
        if (!appsMode)
            return Filter.matching(request.options, search.text);
        if (suggestingModes)
            return modeSuggestions;
        if (searchIdle)
            return [];
        if (emojiEnabled)
            return Emoji.matching(emojiRows, effectiveQuery);
        const apps = route.apps ? Filter.matchingApplications(applications, effectiveQuery, applicationUsage, route.mode === "apps") : [];
        const files = route.files && fileResultQuery === effectiveQuery ? fileResults : [];
        const calculations = route.calculator && calculationQuery === effectiveQuery ? calculationResults : [];
        const clipboard = route.clipboard && clipboardQuery === effectiveQuery ? clipboardResults : [];
        return SearchMode.results(route, apps, files, calculations, clipboard);
    }
    property int selectedIndex: 0
    readonly property bool hasEmojiVariants: emojiEnabled && (results[selectedIndex]?.variants?.length ?? 0) > 1
    property string selectedKey: ""
    readonly property string selectionDescription: {
        if (request.inputOnly || searchIdle)
            return "";
        const selected = results[selectedIndex];
        const result = selected && selected.kind === "emoji" ? Emoji.preferred(selected, emojiChoices) : selected;
        if (!result)
            return waitingMarked ? "Loading results" : emptyMessage;
        return "Selected: " + result.text + (result.contentMatch ? ". File contents" : "") + (result.detail ? ". " + result.detail : "");
    }
    property string announcedSelection: ""
    property string resultsQuery: ""
    property var pendingScrollRestore: null
    property bool keyboardSelection: true
    property bool pointerHintVisible: false
    property real pointerHintOpacity: 0
    property bool pointerPositionKnown: false
    property point lastPointerPosition: Qt.point(0, 0)
    property bool listEdgeFade: true
    property bool animationsEnabled: true
    property bool slideSelection: false
    property bool touchpadMomentum: true
    property bool scrollTrace: false
    readonly property var list: emojiEnabled ? emojiGrid : linearList
    readonly property var scrollViewport: list
    readonly property int emojiColumns: Math.max(1, Math.floor(emojiGrid.width / pickerStyle.emojiCellSize))
    // Travel scales with the picker rows; motion belongs to the shared controller.
    property real touchpadScrollScale: pickerStyle.touchpadScrollScale
    property real mouseWheelStep: pickerStyle.mouseWheelStep
    property alias query: search.text
    property alias invertSelection: pickerStyle.invertSelection
    property alias cornerScale: pickerStyle.cornerScale
    property alias disclosureProgress: pickerStyle.disclosureProgress
    property bool lightScheme: false
    property string fontFamily: ""
    property string monospaceFontFamily: ""
    readonly property bool useSelectionGlass: pickerStyle.selectionGlass && appsMode && !lightScheme
    // Keep the direct stroke on the software renderer, where the backing
    // layer may be cropped at fractional scale.
    readonly property bool outlineOnGlass: useSelectionGlass && GraphicsInfo.api !== GraphicsInfo.Software
    readonly property color baseColor: pickerStyle.base
    readonly property color textColor: pickerStyle.muted
    readonly property color borderColor: pickerStyle.outline
    readonly property color selectedColor: pickerStyle.selectionText
    readonly property font textFont: Qt.font({
        family: root.appsMode ? pickerStyle.launcherFontFamily : pickerStyle.technicalFontFamily,
        pixelSize: pickerStyle.primarySize,
        bold: !root.appsMode
    })
    // Reserve room for both lines even on name-only rows, so switching
    // providers doesn't move the rows under the pointer.
    readonly property real labelHeight: metrics.height + detailMetrics.height
    readonly property int rowHeight: Math.max(pickerStyle.rowHeight,
        (clipboardEnabled ? pickerStyle.thumbnailHeight : 0) + pickerStyle.rowVerticalInset * 2,
        Math.ceil(labelHeight) + pickerStyle.detailSpacing + pickerStyle.rowVerticalInset * 2)
    readonly property int searchHeight: Math.max(pickerStyle.searchHeight, Math.ceil(queryMetrics.height) + pickerStyle.textInset)
    readonly property int expandedFixedHeight: searchHeight + pickerStyle.footerHeight + (request.inputOnly ? 0 : pickerStyle.resultInset * 2)
    readonly property bool appFileList: appsMode && !suggestingModes && (route.apps || route.files)
    readonly property int fileBoundaryIndex: results[0]?.desktopId ? results.findIndex(row => row.kind === "file") : -1
    readonly property int fileBoundaryHeight: fileBoundaryIndex >= 0 ? 2 * pickerStyle.fileBoundaryPadding + 1 : 0
    readonly property real requestedListHeight: {
        if (request.inputOnly || searchIdle)
            return 0;
        const rowsHeight = emojiEnabled ? Math.max(1, Math.ceil(results.length / emojiColumns)) * pickerStyle.emojiCellSize
                                        : Math.max(1, results.length) * rowHeight + fileBoundaryHeight;
        // Recovery instructions can wrap beyond one row on narrow launchers.
        const messageHeight = appsMode && emptyMessage ? emptyLabel.implicitHeight : 0;
        const height = Math.min(listHeightLimit, Math.max(request.minHeight, rowsHeight, messageHeight));
        const peek = Math.round(rowHeight * 2 / 3);
        if (!appFileList || rowsHeight <= height || height < peek)
            return height;

        // When capped, leave enough of the last visible row to show its
        // label through the fade. Count the app/file divider only if it
        // precedes that row.
        let wholeRows = Math.floor((height - peek) / rowHeight);
        if (fileBoundaryIndex >= 0 && wholeRows >= fileBoundaryIndex)
            wholeRows = Math.floor((height - peek - fileBoundaryHeight) / rowHeight);
        const divider = fileBoundaryIndex >= 0 && wholeRows >= fileBoundaryIndex ? fileBoundaryHeight : 0;
        return Math.min(height, Math.max(request.minHeight, wholeRows * rowHeight + divider + peek));
    }
    readonly property int fixedHeight: searchIdle ? searchHeight : expandedFixedHeight
    readonly property alias searchSurface: searchContainer
    readonly property alias resultsSurface: resultsPane
    signal chosen(string text)
    signal appChosen(string desktopId)
    signal fileChosen(string path)
    signal calculationChosen(string value)
    signal clipboardChosen(string entryId)
    signal emojiChosen(string value)
    signal emojiVariantChosen(string base, string value)
    signal globalModeRequested
    signal cancelled

    implicitWidth: request.width
    implicitHeight: fixedHeight + requestedListHeight
    color: useSelectionGlass ? "transparent" : pickerStyle.surface
    radius: pickerStyle.outerRadius
    border.width: outlineOnGlass ? 0 : 1
    border.color: pickerStyle.edge
    // Clip results while the card expands.
    clip: true

    FontMetrics { id: systemFont }
    PickerStyle {
        id: pickerStyle
        launcherFontFamily: root.fontFamily || systemFont.font.family
        technicalFontFamily: root.monospaceFontFamily || "JetBrainsMono Nerd Font"
        launcher: root.appsMode
        palette: root.request.palette
        light: root.lightScheme
    }

    // A recentered/resized surface can generate hover events without physical
    // pointer movement. Establish a fresh baseline after geometry changes.
    onWidthChanged: {
        pointerPositionKnown = false;
        dismissEmojiVariants();
    }
    onHeightChanged: {
        pointerPositionKnown = false;
        dismissEmojiVariants();
    }
    onEnabledChanged: if (!enabled)
        dismissEmojiVariants()
    onVisibleChanged: if (!visible)
        dismissEmojiVariants()
    onXChanged: pointerPositionKnown = false
    onYChanged: pointerPositionKnown = false

    onResultsChanged: {
        dismissEmojiVariants();
        keyboardHighlight.followScroll = false;
        keyboardHighlightMove.stop();
        keyboardHighlight.progress = 1;
        if (touchpadScroll)
            touchpadScroll.stopWheel();
        if (emojiScroll)
            emojiScroll.stopWheel();
        const sameQuery = resultsQuery === search.text;
        const preservedIndex = sameQuery ? results.findIndex(row => SearchResults.key(row) === selectedKey) : -1;
        // Replacing ListView's JS-array model resets its viewport even when the
        // selected result survives. Providers can finish after the user scrolls.
        if (list && sameQuery && preservedIndex >= 0) {
            if (!pendingScrollRestore)
                pendingScrollRestore = {
                    query: search.text,
                    position: list.contentY,
                    atBeginning: list.atYBeginning
                };
            Qt.callLater(restoreScrollPosition);
        } else {
            pendingScrollRestore = null;
        }
        resultsQuery = search.text;
        if (!sameQuery) {
            keyboardSelection = true;
            stopScrolling();
        }
        selectedIndex = preservedIndex >= 0 ? preservedIndex : 0;
        selectedKey = SearchResults.key(results[selectedIndex]);
        if (list && (!sameQuery || preservedIndex < 0))
            scrollToStart();
    }
    onSelectedIndexChanged: selectedKey = SearchResults.key(results[selectedIndex])
    onSelectedKeyChanged: resetPointerHint()
    onKeyboardSelectionChanged: resetPointerHint()
    onAnimationsEnabledChanged: if (!animationsEnabled && pointerHintFade.running)
        pointerHintFade.complete()
    // Coalesce model/index changes so late providers cannot announce a transient
    // row. Counts and delegate reflow alone do not repeat the active selection.
    onSelectionDescriptionChanged: Qt.callLater(announceSelection)

    function announceSelection() {
        if (selectionDescription === announcedSelection)
            return;
        announcedSelection = selectionDescription;
        if (visible && enabled && search.activeFocus && selectionDescription)
            search.Accessible.announce(selectionDescription, Accessible.Polite);
    }

    function activateResult(index) {
        if (!visible || !enabled || request.inputOnly || index < 0 || index >= results.length)
            return;
        stopScrolling();
        keyboardSelection = false;
        selectedIndex = index;
        acceptSelection();
    }

    function activateEmoji(index, anchor, keyboard) {
        if (!visible || !enabled || !emojiEnabled || index < 0 || index >= results.length)
            return;
        stopScrolling();
        keyboardSelection = keyboard;
        selectedIndex = index;
        const row = results[index];
        if ((row.variants || []).length > 1) {
            if (keyboard)
                emojiGrid.positionViewAtIndex(index, GridView.Contain);
            variants.showVariants(row, anchor || emojiGrid, Emoji.preferred(row, emojiChoices).value, keyboard);
        } else
            acceptSelection();
    }

    function dismissEmojiVariants() {
        if (variants)
            variants.close();
    }

    function restoreScrollPosition() {
        const pending = pendingScrollRestore;
        pendingScrollRestore = null;
        if (!pending || pending.query !== search.text)
            return;
        list.forceLayout();
        const scroll = emojiEnabled ? emojiScroll : touchpadScroll;
        list.contentY = pending.atBeginning ? scroll.minimumY : Math.max(scroll.minimumY, Math.min(scroll.maximumY, pending.position));
    }

    function moveSelection(delta) {
        if (!results.length)
            return;
        const from = selectedIndex;
        const next = emojiEnabled
            ? ((from + delta) % results.length + results.length) % results.length
            : Math.max(0, Math.min(results.length - 1, from + delta));
        if (!emojiEnabled && next === from && keyboardSelection)
            return;
        const adjacent = Math.abs(from - next) === 1;
        const slide = adjacent && appsMode && !emojiEnabled && slideSelection && animationsEnabled && keyboardSelection && !invertSelection && linearList.currentItem;
        const previousScroll = slide ? linearList.contentY : 0;
        const previousY = slide ? keyboardHighlight.y : 0;
        // Finish the outgoing paint before navigation can reposition the viewport.
        keyboardHighlight.followScroll = false;
        keyboardHighlightMove.stop();
        keyboardHighlight.progress = 1;
        keyboardSelection = true;
        stopScrolling();
        selectedIndex = next;
        revealKeyboardSelection();
        if (slide && linearList.currentItem) {
            keyboardHighlight.scrollTo = linearList.contentY;
            keyboardHighlight.scrollFrom = Math.max(touchpadScroll.minimumY, Math.min(touchpadScroll.maximumY, previousScroll));
            keyboardHighlight.startOffset = previousY - keyboardHighlight.targetY;
            keyboardHighlight.progress = 0;
            keyboardHighlight.followScroll = keyboardHighlight.scrollFrom !== keyboardHighlight.scrollTo;
            if (keyboardHighlight.followScroll)
                linearList.contentY = keyboardHighlight.scrollFrom;
            keyboardHighlightMove.start();
        }
    }

    function interruptKeyboardScroll() {
        keyboardHighlight.followScroll = false;
        keyboardHighlightMove.complete();
    }

    function revealKeyboardSelection() {
        if (!appsMode || !results.length)
            return;
        const columns = emojiEnabled ? emojiColumns : 1;
        const scroll = emojiEnabled ? emojiScroll : touchpadScroll;
        list.forceLayout();
        if (selectedIndex < columns)
            list.contentY = scroll.minimumY;
        else if (Math.floor(selectedIndex / columns) === Math.floor((results.length - 1) / columns))
            list.contentY = scroll.maximumY;
        else if (listEdgeFade && scroll.maximumY > scroll.minimumY) {
            // Contain only accounts for clipping, not the fade over visible rows.
            const row = list.itemAtIndex(selectedIndex);
            if (!row)
                return;
            const top = emojiEnabled ? Math.floor(selectedIndex / columns) * list.cellHeight + list.originY
                                     : row.y + (selectedIndex === fileBoundaryIndex ? fileBoundaryHeight : 0);
            const height = emojiEnabled ? list.cellHeight : rowHeight;
            const fadeSize = emojiEnabled ? pickerStyle.listFadeSize : linearList.edgeFadeSize;
            const inset = Math.min(fadeSize, Math.max(0, (list.height - height) / 2));
            const position = Math.max(top + height + inset - list.height, Math.min(top - inset, list.contentY));
            list.contentY = Math.max(scroll.minimumY, Math.min(scroll.maximumY, position));
        }
    }

    function moveVertical(direction) {
        if (!emojiEnabled) {
            moveSelection(direction);
            return;
        }
        if (!results.length)
            return;
        const column = selectedIndex % emojiColumns;
        let next = selectedIndex + direction * emojiColumns;
        if (next >= results.length)
            next = column;
        else if (next < 0)
            next = column + Math.floor((results.length - 1 - column) / emojiColumns) * emojiColumns;
        moveSelection(next - selectedIndex);
    }

    function scrollToStart() {
        list.positionViewAtBeginning();
        // Qt positions the first delegate at zero, excluding its leading margin.
        list.contentY = list.originY - list.topMargin;
        const view = list;
        const query = search.text;
        Qt.callLater(() => {
            if (list !== view || search.text !== query || selectedIndex !== 0 || !keyboardSelection || pendingScrollRestore)
                return;
            // The JS model reset can replace contentY after the synchronous
            // positioning, particularly when the viewport was still hidden.
            view.forceLayout();
            view.contentY = view.originY - view.topMargin;
        });
    }

    function resetForOpen() {
        dismissEmojiVariants();
        stopScrolling();
        activatedMode = "";
        search.text = "";
        keyboardSelection = true;
        pointerPositionKnown = false;
        selectedIndex = 0;
        scrollToStart();
        focusSearch();
    }

    function focusSearch() {
        search.forceActiveFocus();
    }

    function activateMode(mode, query) {
        activatedMode = mode;
        search.text = query;
        search.cursorPosition = search.text.length;
        focusSearch();
    }

    function acceptSelection() {
        if (request.inputOnly)
            chosen(search.text);
        else if (results.length) {
            if (appsMode) {
                if (results[selectedIndex].kind === "mode")
                    activateMode(results[selectedIndex].mode, "");
                else if (results[selectedIndex].kind === "emoji")
                    emojiChosen(Emoji.preferred(results[selectedIndex], emojiChoices).value);
                else if (results[selectedIndex].kind === "clipboard")
                    clipboardChosen(results[selectedIndex].clipboardId);
                else if (results[selectedIndex].kind === "calculation")
                    calculationChosen(results[selectedIndex].value);
                else if (results[selectedIndex].kind === "file")
                    fileChosen(results[selectedIndex].path);
                else
                    appChosen(results[selectedIndex].desktopId);
            } else
                chosen(results[selectedIndex].text);
        }
    }

    function movePage(direction) {
        keyboardHighlightMove.complete();
        keyboardSelection = true;
        stopScrolling();
        if (!results.length)
            return;
        const pageHeight = list.height - list.topMargin - list.bottomMargin;
        const pageRows = emojiEnabled ? Math.max(1, Math.floor(pageHeight / pickerStyle.emojiCellSize)) * emojiColumns : Math.max(1, Math.floor(pageHeight / rowHeight));
        selectedIndex = Math.max(0, Math.min(results.length - 1, selectedIndex + direction * pageRows));
        list.positionViewAtIndex(selectedIndex, emojiEnabled ? GridView.Beginning : ListView.Beginning);
        revealKeyboardSelection();
    }

    function pointerMoved(position) {
        if (variants.visible)
            return;
        const globalPosition = mapToGlobal(position.x, position.y);
        const moved = pointerPositionKnown && (Math.abs(globalPosition.x - lastPointerPosition.x) > 0.5 || Math.abs(globalPosition.y - lastPointerPosition.y) > 0.5);
        lastPointerPosition = globalPosition;
        pointerPositionKnown = true;
        if (!moved)
            return;
        resetPointerHint();
        const viewportPosition = mapToItem(list, position.x, position.y);
        if (viewportPosition.x < 0 || viewportPosition.x >= list.width || viewportPosition.y < 0 || viewportPosition.y >= list.height)
            return;
        const index = list.indexAt(viewportPosition.x + list.contentX, viewportPosition.y + list.contentY);
        if (index >= 0 && index === fileBoundaryIndex) {
            const row = list.itemAtIndex(index);
            if (!row || viewportPosition.y + list.contentY < row.y + fileBoundaryHeight)
                return;
        }
        if (index >= 0 && index < results.length) {
            keyboardSelection = false;
            selectedIndex = index;
            if (appsMode && !emojiEnabled)
                pointerHintDelay.restart();
        }
    }

    function resetPointerHint() {
        pointerHintDelay.stop();
        pointerHintFade.stop();
        pointerHintOpacity = 0;
        pointerHintVisible = false;
    }

    Timer {
        id: pointerHintDelay
        interval: 200
        onTriggered: {
            if (!root.visible || !root.enabled || root.keyboardSelection)
                return;
            root.pointerHintVisible = true;
            if (root.animationsEnabled)
                pointerHintFade.start();
            else
                root.pointerHintOpacity = 1;
        }
    }

    NumberAnimation {
        id: pointerHintFade
        target: root
        property: "pointerHintOpacity"
        to: 1
        duration: SharedStyle.hoverMotionDuration
        easing.type: Easing.OutCubic
    }

    // Observe the stable outer item rather than delegates that move as the
    // list filters/scrolls. This handler doesn't consume clicks or wheel input.
    HoverHandler {
        id: pointer
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        blocking: false
        onHoveredChanged: {
            root.pointerPositionKnown = false;
            if (!hovered)
                root.resetPointerHint();
        }
        onPointChanged: {
            if (hovered)
                root.pointerMoved(point.position);
        }
    }

    function stopScrolling() {
        pendingScrollRestore = null;
        interruptKeyboardScroll();
        if (touchpadScroll)
            touchpadScroll.stop();
        if (emojiScroll)
            emojiScroll.stop();
        if (list)
            list.cancelFlick();
    }

    // Observe before descendants accept input; a handler directly on the card
    // only sees events that bubble back from the ListView.
    Item {
        anchors.fill: parent
        z: 1000
        visible: root.scrollTrace
        WheelTrace {
            boundary: "picker"
            enabled: root.scrollTrace
            flickable: root.list
        }
    }

    FontMetrics {
        id: metrics
        font: root.textFont
    }

    FontMetrics {
        id: queryMetrics
        font: search.font
    }

    FontMetrics {
        id: detailMetrics
        font.family: pickerStyle.technicalFontFamily
        font.pixelSize: pickerStyle.secondarySize
    }
    TextMetrics {
        id: actionMetrics
        text: root.clipboardEnabled || root.calculationEnabled ? qsTr("Copy") : root.suggestingModes ? qsTr("Select") : qsTr("Open")
        font.family: pickerStyle.actionFontFamily
        font.pixelSize: root.appsMode ? 14 : 13
    }

    component ResultScrollIndicator: Shared.PopupScrollIndicator {
        enabled: root.appsMode
        animationsEnabled: root.animationsEnabled
        anchors.topMargin: pickerStyle.resultInset
        anchors.bottomMargin: pickerStyle.resultInset
        x: view.x + view.width - width - 3
        width: SharedStyle.scrollBarWidth
        z: 1
        padding: 2.5
        thumbRadius: 1.5
        thumbColor: pressed ? pickerStyle.foreground : Qt.rgba(pickerStyle.muted.r, pickerStyle.muted.g, pickerStyle.muted.b, 0.60)
    }

    Item {
        id: contents
        anchors.fill: parent

        Item {
            id: searchContainer
            objectName: "searchContainer"
            width: parent.width
            height: root.searchHeight

            Item {
                objectName: "searchIcon"
                opacity: root.appsMode ? 0.85 : 0.5
                x: pickerStyle.searchIconInset
                anchors.verticalCenter: parent.verticalCenter
                width: pickerStyle.searchIconSize
                height: pickerStyle.searchIconSize

                Shape {
                    visible: !modeIcon.visible
                    anchors.centerIn: parent
                    width: root.appsMode ? pickerStyle.searchIconSize : 20
                    height: width
                    preferredRendererType: Shape.CurveRenderer
                    // Size the vector outline, not a rendered icon texture.
                    ShapePath {
                        strokeColor: root.appsMode ? "transparent" : pickerStyle.secondary
                        strokeWidth: 1.8
                        capStyle: ShapePath.RoundCap
                        fillColor: "transparent"
                        PathSvg { path: "M14 8 A6 6 0 1 1 2 8 A6 6 0 1 1 14 8 Z M12.25 12.25 L18 18" }
                    }
                    ShapePath {
                        strokeWidth: 0
                        strokeColor: "transparent"
                        fillColor: root.appsMode ? pickerStyle.secondary : "transparent"
                        fillRule: ShapePath.OddEvenFill
                        scale: Qt.size(pickerStyle.searchIconSize / 20, pickerStyle.searchIconSize / 20)
                        PathSvg {
                            // One outline joins the handle and ring without a seam.
                            path: "M13.382 12.024 L18.679 17.321 A.96 .96 0 0 1 17.321 18.679 L12.024 13.382 A6.72 6.72 0 1 1 13.382 12.024 Z M13.28 8 A5.28 5.28 0 1 1 2.72 8 A5.28 5.28 0 1 1 13.28 8 Z"
                        }
                    }
                }
                Text {
                    id: modeIcon
                    objectName: "activeModeIcon"
                    readonly property rect ink: modeInk.tightBoundingRect
                    readonly property real inkExtent: Math.max(ink.width, ink.height)
                    // A font's line box is not the visible outline of its glyph.
                    transformOrigin: Item.TopLeft
                    scale: inkExtent > 0 ? pickerStyle.searchIconInkSize / inkExtent : 1
                    x: parent.width / 2 - (ink.x + ink.width / 2) * scale
                    y: parent.height / 2 - (baselineOffset + ink.y + ink.height / 2) * scale
                    visible: text.length > 0
                    text: !root.appsMode ? "" : root.emojiEnabled ? "󰞅" : root.clipboardEnabled ? "󰅌"
                        : !root.suggestingModes && root.modeInfo?.mode !== "auto" ? root.modeInfo?.iconGlyph ?? "" : ""
                    textFormat: Text.PlainText
                    font.family: pickerStyle.technicalFontFamily
                    font.pixelSize: pickerStyle.searchIconSize
                    color: pickerStyle.secondary
                }
                TextMetrics {
                    id: modeInk
                    font: modeIcon.font
                    text: modeIcon.text
                }
            }

            TextInput {
                id: search
                objectName: "search"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: pickerStyle.labelInset
                anchors.rightMargin: pickerStyle.textInset + (providerNotice.visible ? providerNotice.width + pickerStyle.rowInset : 0)
                height: Math.ceil(queryMetrics.height) + 4
                verticalAlignment: TextInput.AlignVCenter
                font.family: root.appsMode ? pickerStyle.launcherFontFamily : pickerStyle.technicalFontFamily
                font.pixelSize: pickerStyle.querySize
                font.weight: root.appsMode ? Font.Medium : Font.Bold
                color: pickerStyle.foreground
                selectionColor: root.borderColor
                selectedTextColor: root.baseColor
                clip: true
                focus: true
                selectByMouse: true
                Accessible.name: root.emojiEnabled ? "Emoji" : root.clipboardEnabled ? "Clipboard history" : root.prompt
                Accessible.searchEdit: !root.request.inputOnly
                Accessible.description: root.request.inputOnly ? "Enter accepts typed text. Escape cancels." : (root.emojiEnabled ? "Arrow keys select an emoji. Enter copies. Shift+Enter opens available skin tone variants. " : "Up and Down or Tab and Shift+Tab select a result. Enter activates. ") + "Page Up and Page Down move by a page. Escape cancels." + (root.selectionDescription ? " " + root.selectionDescription : "")
                onAccepted: root.acceptSelection()
                onTextChanged: {
                    if (!root.appsMode)
                        return;
                    const command = SearchMode.command(text);
                    if (command)
                        root.activateMode(command.mode, command.query);
                }
                Keys.onEscapePressed: root.cancelled()
                Keys.onDownPressed: root.moveVertical(1)
                Keys.onUpPressed: root.moveVertical(-1)
                Keys.onTabPressed: {
                    if (root.suggestingModes)
                        root.acceptSelection();
                    else
                        root.moveSelection(1);
                }
                Keys.onBacktabPressed: root.moveSelection(-1)
                Keys.onPressed: event => {
                    if (root.hasEmojiVariants && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & ~Qt.KeypadModifier) === Qt.ShiftModifier) {
                        root.activateEmoji(root.selectedIndex, emojiGrid.currentItem, true);
                        event.accepted = true;
                    } else if (root.emojiEnabled && (event.key === Qt.Key_Left || event.key === Qt.Key_Right) && !(event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier | Qt.AltModifier | Qt.MetaModifier))) {
                        root.moveSelection(event.key === Qt.Key_Right ? 1 : -1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Backspace && search.text.length === 0 && (root.activatedMode || root.selectedMode) !== "auto" && root.appsMode) {
                        root.activatedMode = "auto";
                        root.globalModeRequested();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
                        root.movePage(event.key === Qt.Key_PageDown ? 1 : -1);
                        event.accepted = true;
                    }
                }
                Component.onCompleted: forceActiveFocus()

                Text {
                    objectName: "searchPlaceholder"
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: search.text.length === 0
                    text: root.appsMode && root.modeInfo && root.modeInfo.mode !== "auto" ? root.modeInfo.detail : root.prompt
                    textFormat: Text.PlainText
                    font: search.font
                    color: pickerStyle.secondary
                    opacity: root.appsMode ? 1 : 0.5
                    elide: Text.ElideRight
                    Accessible.ignored: true
                }
            }

            Text {
                id: providerNotice
                objectName: "providerNotice"
                visible: root.providerError && root.results.length > 0 && !root.searchIdle
                anchors.right: parent.right
                anchors.rightMargin: pickerStyle.textInset
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width * 0.45)
                text: root.providerMessage
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: pickerStyle.technicalFontFamily
                font.pixelSize: pickerStyle.hintSize
                color: pickerStyle.error
            }

            Rectangle {
                objectName: "searchDivider"
                anchors.bottom: parent.bottom
                x: pickerStyle.textInset
                width: parent.width - pickerStyle.textInset * 2
                height: 1
                visible: !root.searchIdle
                color: pickerStyle.separator
            }
        }

        Item {
            id: resultsPane
            objectName: "resultsPane"
            // Keep the native input region and the list on the same inset.
            anchors.top: searchContainer.bottom
            width: parent.width
            // Lay out against the animated card size, not the requested
            // size, so content and border shrink in the same rendered frame.
            height: root.request.inputOnly ? 0 : Math.max(0, root.height - root.searchHeight - pickerStyle.footerHeight)
            visible: height > 0

            // One backing for the whole card, including the idle query. Tint
            // selection before applying opacity, clipped to the list viewport.
            Rectangle {
                objectName: "selectionGlass"
                parent: root
                z: -1
                anchors.fill: parent
                visible: root.useSelectionGlass
                radius: root.radius
                color: pickerStyle.base
                opacity: pickerStyle.surface.a
                layer.enabled: root.useSelectionGlass
                border.width: root.outlineOnGlass ? 1 : 0
                // The layer applies opacity to the fill, tint and stroke together.
                // Compensate the stroke so it retains the standard edge opacity.
                border.color: Qt.rgba(pickerStyle.edge.r, pickerStyle.edge.g, pickerStyle.edge.b,
                    Math.min(1, pickerStyle.edge.a / opacity))

                Item {
                    id: selectionGlassViewport
                    x: resultsPane.x + linearList.x
                    y: resultsPane.y + linearList.y
                    width: linearList.width
                    height: linearList.height
                    visible: linearList.visible && !root.invertSelection
                    clip: true
                    layer.enabled: root.useSelectionGlass && linearList.fadeEdges
                    layer.effect: Shared.ListEdgeFade {
                        fadeSize: linearList.edgeFadeSize
                        fadeTop: linearList.fadeTop
                        fadeBottom: linearList.fadeBottom
                    }

                    Rectangle {
                        objectName: "keyboardGlassTint"
                        x: keyboardHighlight.x
                        y: keyboardHighlight.y - linearList.contentY
                        width: keyboardHighlight.width
                        height: keyboardHighlight.height
                        radius: pickerStyle.innerRadius
                        color: pickerStyle.glassSelectionTint
                        border.width: 1
                        border.color: pickerStyle.selectionRim
                        visible: keyboardHighlight.visible
                    }
                }
            }

            ListView {
                id: linearList
                objectName: "results"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: root.appsMode ? 0 : pickerStyle.resultInset
                anchors.rightMargin: anchors.leftMargin
                readonly property int edgeFadeSize: root.appFileList ? pickerStyle.appFileFadeSize : pickerStyle.listFadeSize
                y: pickerStyle.resultInset
                height: Math.max(0, parent.height - 2 * y)
                clip: true
                visible: !root.emojiEnabled
                model: root.emojiEnabled ? [] : root.results
                currentIndex: root.selectedIndex
                Accessible.role: Accessible.List
                Accessible.name: "Results"
                boundsBehavior: Flickable.StopAtBounds
                Rectangle {
                    id: keyboardHighlight
                    objectName: "keyboardHighlight"
                    parent: linearList.contentItem
                    // ListView estimates originY when delegates have different
                    // heights. Use the actual row and its bottom-aligned paint
                    // once the matching delegate exists.
                    property Item presentedRow: null
                    readonly property real targetY: {
                        if (presentedRow?.index === root.selectedIndex)
                            return presentedRow.y + presentedRow.height - height;
                        // A model reset can briefly leave the selected row unbuilt.
                        return root.useSelectionGlass ? linearList.originY + root.selectedIndex * height
                            + (root.fileBoundaryIndex >= 0 && root.selectedIndex >= root.fileBoundaryIndex ? root.fileBoundaryHeight : 0) : 0;
                    }
                    property real startOffset: 0
                    property real progress: 1
                    property bool followScroll: false
                    property real scrollFrom: 0
                    property real scrollTo: 0
                    onProgressChanged: if (followScroll) {
                        const position = scrollFrom + (scrollTo - scrollFrom) * progress;
                        linearList.contentY = Math.max(touchpadScroll.minimumY, Math.min(touchpadScroll.maximumY, position));
                        if (progress === 1)
                            followScroll = false;
                    }
                    y: targetY + startOffset * (1 - progress)
                    z: -1
                    x: pickerStyle.selectionInset
                    width: Math.max(0, linearList.width - 2 * x)
                    height: root.rowHeight
                    visible: root.appsMode && root.keyboardSelection && !root.invertSelection
                        && (root.useSelectionGlass ? root.selectedIndex >= 0 && root.selectedIndex < root.results.length : linearList.currentItem !== null)
                    opacity: progress < 1 ? 1 : 0
                    radius: pickerStyle.innerRadius
                    color: root.useSelectionGlass ? "transparent" : pickerStyle.listSelection
                    border.width: root.useSelectionGlass ? 0 : 1
                    border.color: pickerStyle.selectionRim
                    Accessible.ignored: true
                    readonly property bool motionEnabled: root.animationsEnabled && root.slideSelection
                    onMotionEnabledChanged: if (!motionEnabled)
                        keyboardHighlightMove.complete()
                    onVisibleChanged: if (!visible)
                        root.interruptKeyboardScroll()

                    NumberAnimation {
                        id: keyboardHighlightMove
                        target: keyboardHighlight
                        property: "progress"
                        to: 1
                        duration: SharedStyle.hoverMotionDuration
                        easing.type: Easing.OutCubic
                    }
                }
                Shared.TouchpadScrollController {
                    id: touchpadScroll
                    objectName: "touchpadScrollController"
                    traceContext: root.scrollTrace ? "list" : ""
                    includeMargins: true
                    flickable: linearList
                    speed: root.touchpadScrollScale
                    wheelStep: root.mouseWheelStep
                    onScrollInput: root.interruptKeyboardScroll()
                    enabled: root.touchpadMomentum && linearList.visible && linearList.enabled && root.visible
                }
                // Pointer handlers dispatch in reverse declaration order. Trace
                // before the touchpad controller accepts its pixel gestures.
                WheelTrace {
                    boundary: "list"
                    enabled: root.scrollTrace
                    flickable: linearList
                }
                // Fade only overflowing edges. End rows remain fully readable.
                readonly property bool fadeEdges: root.listEdgeFade && height > 0 && touchpadScroll.maximumY > touchpadScroll.minimumY && GraphicsInfo.api !== GraphicsInfo.Software
                readonly property bool fadeTop: contentY > touchpadScroll.minimumY + 0.5
                readonly property bool fadeBottom: contentY < touchpadScroll.maximumY - 0.5
                Controls.ScrollBar.vertical: ResultScrollIndicator {
                    view: linearList
                }
                layer.enabled: fadeEdges
                layer.effect: Shared.ListEdgeFade {
                    objectName: "listEdgeFade"
                    fadeSize: linearList.edgeFadeSize
                    fadeTop: linearList.fadeTop
                    fadeBottom: linearList.fadeBottom
                }
                onCurrentIndexChanged: {
                    if (root.keyboardSelection)
                        positionViewAtIndex(currentIndex, ListView.Contain);
                }
                onDraggingChanged: if (dragging)
                    root.interruptKeyboardScroll()

                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    objectName: "resultRow" + index
                    readonly property bool selected: index === root.selectedIndex
                    readonly property bool showActionHint: width >= 378
                    readonly property bool imageEntry: modelData.kind === "clipboard" && !!modelData.image
                    readonly property string thumbnailSource: modelData.kind === "clipboard" ? root.clipboardPreviews[modelData.clipboardId] || modelData.thumbnailSource || "" : ""
                    readonly property bool hasThumbnail: thumbnailSource.length > 0
                    width: linearList.width
                    height: root.rowHeight + (index === root.fileBoundaryIndex ? root.fileBoundaryHeight : 0)
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.text
                    Accessible.description: modelData.contentMatch ? qsTr("File contents · %1").arg(modelData.detail) : modelData.detail || ""
                    Accessible.selectable: true
                    Accessible.selected: selected
                    Accessible.onPressAction: root.activateResult(index)

                    Binding {
                        target: keyboardHighlight
                        property: "presentedRow"
                        value: row
                        when: row.selected
                        restoreMode: Binding.RestoreNone
                    }

                    Rectangle {
                        objectName: "fileBoundary"
                        visible: row.index === root.fileBoundaryIndex
                        y: pickerStyle.fileBoundaryPadding
                        x: pickerStyle.rowInset
                        width: parent.width - x - pickerStyle.rowInset
                        height: 1
                        color: pickerStyle.separator
                    }

                    Rectangle {
                        id: rowBackground
                        visible: !keyboardHighlight.visible || keyboardHighlight.progress === 1
                        anchors.bottom: parent.bottom
                        x: pickerStyle.selectionInset
                        width: Math.max(0, parent.width - 2 * x)
                        height: root.rowHeight
                        color: root.invertSelection ? (row.selected ? pickerStyle.selection : "transparent") : root.useSelectionGlass ? "transparent" : pointerMotion.mix("transparent", pickerStyle.listSelection, pickerStyle.listPressedSelection)
                        radius: pickerStyle.innerRadius
                        border.width: root.appsMode && !root.useSelectionGlass && !root.invertSelection ? 1 : 0
                        border.color: root.keyboardSelection ? (row.selected ? pickerStyle.selectionRim : "transparent")
                            : pointerMotion.mix("transparent", pickerStyle.selectionRim, pickerStyle.selectionRim)
                    }

                    Rectangle {
                        parent: selectionGlassViewport
                        x: rowBackground.x
                        y: row.y + rowBackground.y - linearList.contentY
                        width: rowBackground.width
                        height: rowBackground.height
                        radius: pickerStyle.innerRadius
                        visible: root.useSelectionGlass && !root.keyboardSelection && rowBackground.visible
                            && (pointerMotion.hoverAmount > 0 || pointerMotion.pressAmount > 0)
                        color: pointerMotion.mix("transparent", pickerStyle.glassSelectionTint, pickerStyle.glassPressedTint)
                        border.width: 1
                        border.color: pointerMotion.mix("transparent", pickerStyle.selectionRim, pickerStyle.selectionRim)
                    }

                    Shared.PointerMotion {
                        id: pointerMotion
                        objectName: "rowPointerMotion"
                        animationsEnabled: root.animationsEnabled && !root.invertSelection
                        interactive: root.enabled && root.visible
                        visualFocus: root.keyboardSelection
                        // Selection is already qualified by physical pointer movement.
                        // Never let delegate hover events choose a row during reflow.
                        hovered: row.selected
                        pressed: rowMouse.pressed && !root.keyboardSelection && root.enabled
                    }

                    Image {
                        id: appIcon
                        objectName: "resultImage"
                        anchors.left: parent.left
                        anchors.leftMargin: pickerStyle.rowInset
                        anchors.verticalCenter: rowBackground.verticalCenter
                        // Reserve from listing metadata, not asynchronous preview arrival.
                        width: row.imageEntry ? Math.min(pickerStyle.thumbnailWidth, Math.floor(row.width / 4)) : pickerStyle.iconSize
                        height: row.imageEntry ? pickerStyle.thumbnailHeight : pickerStyle.iconSize
                        sourceSize.width: width * Screen.devicePixelRatio
                        sourceSize.height: height * Screen.devicePixelRatio
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        cache: !row.hasThumbnail
                        visible: root.appsMode && !row.modelData.iconGlyph && status === Image.Ready
                        source: root.appsMode ? (row.hasThumbnail ? row.thumbnailSource : row.modelData.iconSource || "") : ""
                        layer.enabled: fileIconBadge.visible && GraphicsInfo.api !== GraphicsInfo.Software
                        layer.effect: MultiEffect {
                            autoPaddingEnabled: false
                            maskEnabled: true
                            maskInverted: true
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1
                            maskSource: fileBadgeCutout
                        }
                    }

                    Item {
                        id: fileBadgeCutout
                        anchors.fill: appIcon
                        visible: false
                        layer.enabled: appIcon.layer.enabled
                        Repeater {
                            // Expand the badge's alpha rather than cutting out
                            // its bounding box. All copies share the badge image.
                            model: appIcon.layer.enabled
                                ? [Qt.point(0, 0), Qt.point(-1, 0), Qt.point(1, 0), Qt.point(0, -1), Qt.point(0, 1),
                                   Qt.point(-0.7, -0.7), Qt.point(0.7, -0.7), Qt.point(-0.7, 0.7), Qt.point(0.7, 0.7)]
                                : []
                            Image {
                                required property point modelData
                                x: fileIconBadge.x + badgeImage.x - appIcon.x + modelData.x
                                y: fileIconBadge.y + badgeImage.y - appIcon.y + modelData.y
                                width: badgeImage.width
                                height: badgeImage.height
                                source: badgeImage.source
                                sourceSize: badgeImage.sourceSize
                                asynchronous: badgeImage.asynchronous
                                fillMode: badgeImage.fillMode
                            }
                        }
                    }

                    Item {
                        id: fileIconBadge
                        objectName: "fileIconBadge"
                        anchors.right: appIcon.right
                        anchors.bottom: appIcon.bottom
                        anchors.rightMargin: -2
                        anchors.bottomMargin: -2
                        width: pickerStyle.badgeSize
                        height: width
                        visible: appIcon.visible && badgeImage.status === Image.Ready
                        Accessible.ignored: true
                        Image {
                            id: badgeImage
                            anchors.fill: parent
                            anchors.margins: 1
                            source: row.modelData.badgeSource || ""
                            sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
                            asynchronous: true
                            fillMode: Image.PreserveAspectFit
                        }
                    }

                    Text {
                        objectName: "resultGlyph"
                        anchors.centerIn: appIcon
                        visible: root.appsMode && (!!row.modelData.iconGlyph || appIcon.status === Image.Null || appIcon.status === Image.Error)
                        Accessible.ignored: true
                        text: row.modelData.iconGlyph || (row.modelData.kind === "clipboard" ? "󰅌" : "◇")
                        font.family: pickerStyle.technicalFontFamily
                        font.pixelSize: pickerStyle.glyphSize
                        font.bold: true
                        color: row.selected && root.invertSelection ? pickerStyle.selectionText : pickerStyle.secondary
                    }

                    Item {
                        id: labelLane
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: root.appsMode ? pickerStyle.rowInset + appIcon.width + pickerStyle.iconGap : pickerStyle.rowInset
                        anchors.rightMargin: pickerStyle.rowInset
                        anchors.verticalCenter: rowBackground.verticalCenter
                        height: labels.implicitHeight
                        readonly property bool hintShown: returnHint.visible && returnHint.opacity > 0
                        readonly property bool canMask: GraphicsInfo.api !== GraphicsInfo.Software
                        readonly property real hintEdge: Math.min(width, Math.max(0, (openHint.visible ? openHint.x : returnHint.x) - x - 6))
                        readonly property real fadeEdge: Math.max(0, hintEdge - 28)

                        Item {
                            // The hint only masks paint. Keep elision and label
                            // geometry stable as this row gains or loses selection.
                            width: labelLane.hintShown && !labelLane.canMask ? labelLane.hintEdge : labelLane.width
                            height: parent.height
                            clip: labelLane.hintShown && !labelLane.canMask
                            layer.enabled: labelLane.hintShown && labelLane.canMask
                            layer.effect: MultiEffect {
                                id: labelMask
                                autoPaddingEnabled: false
                                maskEnabled: true
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1
                                maskSource: Rectangle {
                                    parent: labelMask
                                    width: labelMask.width
                                    height: labelMask.height
                                    visible: false
                                    layer.enabled: true
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop {
                                            position: labelLane.fadeEdge / Math.max(1, labelLane.width)
                                            color: "white"
                                        }
                                        GradientStop {
                                            position: labelLane.hintEdge / Math.max(1, labelLane.width)
                                            color: Qt.rgba(1, 1, 1, 1 - returnHint.opacity)
                                        }
                                    }
                                }
                            }

                            Column {
                                id: labels
                                width: labelLane.width
                                spacing: pickerStyle.detailSpacing

                                Text {
                                    objectName: "resultLabel"
                                    Accessible.ignored: true
                                    width: parent.width
                                    text: row.modelData.text
                                    textFormat: Text.PlainText
                                    font: root.appsMode && row.modelData.kind === "calculation"
                                        ? Qt.font({family: pickerStyle.technicalFontFamily, pixelSize: pickerStyle.primarySize}) : root.textFont
                                    color: row.selected ? pickerStyle.selectionText : pickerStyle.primaryInk
                                    elide: Text.ElideRight
                                }

                                Text {
                                    objectName: "resultDetail"
                                    Accessible.ignored: true
                                    width: parent.width
                                    visible: !!row.modelData.detail
                                    text: row.modelData.contentMatch ? qsTr("File contents · %1").arg(row.modelData.detail) : row.modelData.detail || ""
                                    textFormat: Text.PlainText
                                    font: detailMetrics.font
                                    opacity: root.appsMode ? 0.88 : 1
                                    color: row.selected ? pickerStyle.selectionSecondary : pickerStyle.secondary
                                    elide: Text.ElideMiddle
                                }
                            }
                        }
                    }

                    Text {
                        id: openHint
                        objectName: "resultOpenHint"
                        anchors.right: returnHint.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: returnHint.verticalCenter
                        anchors.alignWhenCentered: false
                        text: actionMetrics.text
                        font: actionMetrics.font
                        color: pickerStyle.actionInk
                        visible: returnHint.visible && row.showActionHint
                        opacity: returnHint.opacity
                        Accessible.ignored: true
                    }

                    Rectangle {
                        id: returnHint
                        objectName: "resultReturnHint"
                        anchors.right: parent.right
                        anchors.rightMargin: pickerStyle.rowInset
                        anchors.verticalCenter: rowBackground.verticalCenter
                        width: 32
                        height: 25
                        radius: 5
                        color: pickerStyle.keycapFill
                        border.width: 1
                        border.color: pickerStyle.keycapEdge
                        visible: root.appsMode && row.selected && (root.keyboardSelection || root.pointerHintVisible)
                        opacity: root.keyboardSelection ? 1 : root.pointerHintOpacity
                        Accessible.ignored: true
                        Shape {
                            anchors.centerIn: parent
                            width: 17
                            height: width
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: pickerStyle.actionInk
                                strokeWidth: 1.6
                                scale: Qt.size(17 / 16, 17 / 16)
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                fillColor: "transparent"
                                PathSvg { path: "M13 3.5v4a2 2 0 0 1-2 2H1.5m4-4-4 4 4 4" }
                            }
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: rowBackground.height
                        onPressed: root.stopScrolling()
                        onClicked: root.activateResult(row.index)
                    }
                }
            }

            GridView {
                id: emojiGrid
                objectName: "emojiGrid"
                anchors.fill: parent
                anchors.leftMargin: pickerStyle.resultInset
                anchors.rightMargin: pickerStyle.resultInset
                topMargin: pickerStyle.resultInset
                bottomMargin: topMargin
                visible: root.emojiEnabled
                clip: true
                model: root.emojiEnabled ? root.results : []
                currentIndex: root.selectedIndex
                cellWidth: width / root.emojiColumns
                cellHeight: pickerStyle.emojiCellSize
                boundsBehavior: Flickable.StopAtBounds
                Accessible.role: Accessible.List
                Accessible.name: "Emoji"
                onCurrentIndexChanged: {
                    if (root.keyboardSelection)
                        positionViewAtIndex(currentIndex, GridView.Contain);
                }
                Shared.TouchpadScrollController {
                    id: emojiScroll
                    traceContext: root.scrollTrace ? "emoji" : ""
                    includeMargins: true
                    flickable: emojiGrid
                    speed: root.touchpadScrollScale
                    wheelStep: root.mouseWheelStep
                    enabled: root.touchpadMomentum && emojiGrid.visible && root.visible
                }
                WheelTrace {
                    boundary: "list"
                    enabled: root.scrollTrace
                    flickable: emojiGrid
                }
                Controls.ScrollBar.vertical: ResultScrollIndicator {
                    view: emojiGrid
                }
                layer.enabled: root.listEdgeFade && height > 0 && emojiScroll.maximumY > emojiScroll.minimumY && GraphicsInfo.api !== GraphicsInfo.Software
                layer.effect: Shared.ListEdgeFade {
                    fadeSize: pickerStyle.listFadeSize
                    fadeTop: emojiGrid.contentY > emojiGrid.originY + 0.5
                    fadeBottom: emojiGrid.contentY + emojiGrid.height < emojiGrid.originY + emojiGrid.contentHeight - 0.5
                }
                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    objectName: "emojiCell" + index
                    width: emojiGrid.cellWidth
                    height: emojiGrid.cellHeight
                    readonly property bool selected: index === root.selectedIndex
                    Accessible.role: Accessible.ListItem
                    Accessible.name: Emoji.preferred(modelData, root.emojiChoices).text
                    Accessible.description: modelData.detail + ((modelData.variants || []).length > 1 ? ". Press to choose a skin tone." : "")
                    Accessible.selectable: true
                    Accessible.selected: selected
                    Accessible.onPressAction: root.activateEmoji(index, cell, true)
                    Shared.PointerMotion {
                        id: emojiMotion
                        animationsEnabled: root.animationsEnabled
                        interactive: root.enabled && root.visible
                        visualFocus: root.keyboardSelection
                        hovered: cell.selected
                        pressed: emojiMouse.pressed && !root.keyboardSelection
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: pickerStyle.emojiCellInset
                        radius: 4
                        color: emojiMotion.mix("transparent", pickerStyle.selection, pickerStyle.pressedSelection)
                    }
                    Text {
                        anchors.centerIn: parent
                        text: Emoji.preferred(cell.modelData, root.emojiChoices).value
                        textFormat: Text.PlainText
                        font.family: pickerStyle.emojiFontFamily
                        font.pixelSize: pickerStyle.emojiSize
                        color: pickerStyle.foreground
                        Accessible.ignored: true
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.rightMargin: pickerStyle.emojiCellInset + 4
                        anchors.bottomMargin: pickerStyle.emojiCellInset + 4
                        width: 3
                        height: 3
                        radius: 1.5
                        visible: (cell.modelData.variants || []).length > 1
                        color: pickerStyle.secondary
                        opacity: 0.5
                    }
                    MouseArea {
                        id: emojiMouse
                        anchors.fill: parent
                        onPressed: root.stopScrolling()
                        onClicked: root.activateEmoji(cell.index, cell, false)
                    }
                }
            }

            Shared.PopupWaitingMark {
                anchors.centerIn: parent
                visible: root.waitingMarked
                color: pickerStyle.secondary
                Accessible.ignored: true
            }

            Text {
                id: emptyLabel
                objectName: "emptyStatus"
                anchors.centerIn: parent
                width: Math.max(0, parent.width - pickerStyle.textInset * 2)
                height: root.appsMode ? Math.min(implicitHeight, parent.height) : implicitHeight
                clip: root.appsMode && height < implicitHeight
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: text.length > 0
                text: root.emptyMessage
                textFormat: Text.PlainText
                font: root.appsMode ? Qt.font({
                    family: pickerStyle.technicalFontFamily,
                    pixelSize: pickerStyle.emptyStatusSize
                }) : root.textFont
                Accessible.ignored: root.appsMode
                color: root.providerError ? pickerStyle.error : pickerStyle.secondary
            }
        }

        Item {
            objectName: "footer"
            anchors.top: resultsPane.bottom
            width: parent.width
            visible: !root.appsMode
            height: pickerStyle.footerHeight
            opacity: 0.25
            Rectangle {
                x: pickerStyle.textInset
                width: parent.width - pickerStyle.textInset * 2
                height: 1
                color: root.borderColor
                opacity: 0.3
            }
            Text {
                objectName: "providerStatus"
                x: pickerStyle.textInset
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - pickerStyle.textInset * 2 - (actionHint.visible ? actionHint.width + pickerStyle.rowInset : 0))
                elide: Text.ElideRight
                text: "esc cancel"
                font.family: pickerStyle.technicalFontFamily
                font.pixelSize: pickerStyle.hintSize
                color: pickerStyle.secondary
            }
            Text {
                id: actionHint
                objectName: "actionHint"
                anchors.right: parent.right
                anchors.rightMargin: pickerStyle.textInset
                anchors.verticalCenter: parent.verticalCenter
                visible: (root.request.inputOnly || root.results.length > 0) && parent.width >= 280
                text: root.request.inputOnly ? "enter accept" : "enter select"
                font.family: pickerStyle.technicalFontFamily
                font.pixelSize: pickerStyle.hintSize
                color: pickerStyle.secondary
            }
        }
    }

    EmojiVariants {
        id: variants
        objectName: "emojiVariants"
        host: root
        style: pickerStyle
        animationsEnabled: root.animationsEnabled
        onChosen: (base, value) => root.emojiVariantChosen(base, value)
        onClosed: {
            root.pointerPositionKnown = false;
            if (root.enabled && root.visible)
                root.focusSearch();
        }
    }
}
