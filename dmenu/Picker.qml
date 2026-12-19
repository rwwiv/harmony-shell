pragma ComponentBehavior: Bound

import QtQuick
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
    property var applicationUsage: null
    property var fileResults: []
    property string fileResultQuery: ""
    property string fileSearchStatus: "idle"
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
    readonly property string providerMessage: {
        if (emojiEnabled)
            return emojiStatus === "error" ? "Emoji catalogue unavailable" : emojiPreferenceError;
        if (providerStatus === "searching")
            return calculationEnabled ? "Calculating…" : clipboardEnabled ? "Searching clipboard…" : "Searching files…";
        if (!providerError)
            return "";
        if (providerStatus === "unavailable")
            return calculationEnabled ? "Calculator unavailable · check Numbat" : clipboardEnabled ? "Clipboard unavailable" : "File search unavailable · start LocalSearch";
        const operation = calculationEnabled ? "Calculation" : clipboardEnabled ? "Clipboard search" : "File search";
        return operation + (providerStatus === "timeout" ? " timed out" : " failed");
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
        const apps = route.apps ? Filter.matchingApplications(applications, effectiveQuery, applicationUsage) : [];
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
        return result ? "Selected: " + result.text + (result.detail ? ". " + result.detail : "") : "No results";
    }
    property string announcedSelection: ""
    property string resultsQuery: ""
    property var pendingScrollRestore: null
    property bool keyboardSelection: true
    property bool pointerPositionKnown: false
    property point lastPointerPosition: Qt.point(0, 0)
    property bool listEdgeFade: true
    property bool animationsEnabled: true
    property bool touchpadMomentum: true
    property bool scrollTrace: false
    readonly property var list: emojiEnabled ? emojiGrid : linearList
    readonly property var scrollViewport: list
    readonly property int emojiColumns: Math.max(1, Math.floor((width - pickerStyle.resultInset * 2) / pickerStyle.emojiCellSize))
    // Travel scales with the picker rows; motion belongs to the shared controller.
    property real touchpadScrollScale: 3.5
    property real mouseWheelStep: pickerStyle.mouseWheelStep
    property alias query: search.text
    property alias invertSelection: pickerStyle.invertSelection
    property alias cornerScale: pickerStyle.cornerScale
    property bool lightScheme: false
    readonly property color baseColor: pickerStyle.base
    readonly property color textColor: pickerStyle.muted
    readonly property color borderColor: pickerStyle.outline
    readonly property color selectedColor: pickerStyle.selectionText
    readonly property font textFont: Qt.font({
        family: pickerStyle.fontFamily,
        pixelSize: pickerStyle.primarySize,
        bold: pickerStyle.primaryBold
    })
    // Measure the actual font pairs. A taller calculation must not clip, and
    // switching providers must not move the rows under the pointer.
    readonly property real labelHeight: appsMode
        ? Math.max(metrics.height, calculationMetrics.height) + descriptionMetrics.height
        : metrics.height + detailMetrics.height
    readonly property int rowHeight: Math.max(pickerStyle.rowHeight, Math.ceil(labelHeight) + pickerStyle.detailSpacing + pickerStyle.rowVerticalInset * 2)
    readonly property int searchHeight: Math.max(pickerStyle.searchHeight, Math.ceil(queryMetrics.height) + 20)
    readonly property int expandedFixedHeight: searchHeight + pickerStyle.footerHeight + (request.inputOnly ? 0 : pickerStyle.resultInset * 2)
    readonly property int fileBoundaryIndex: results[0]?.desktopId ? results.findIndex(row => row.kind === "file") : -1
    readonly property int fileBoundaryHeight: fileBoundaryIndex >= 0 ? 2 * pickerStyle.fileBoundaryPadding + 1 : 0
    readonly property real requestedListHeight: request.inputOnly || searchIdle ? 0 : Math.min(listHeightLimit, Math.max(request.minHeight, emojiEnabled ? Math.max(1, Math.ceil(results.length / emojiColumns)) * pickerStyle.emojiCellSize : Math.max(1, results.length) * rowHeight + fileBoundaryHeight))
    readonly property int fixedHeight: searchIdle ? searchHeight : expandedFixedHeight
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
    color: pickerStyle.surface
    radius: pickerStyle.outerRadius
    border.width: 1
    border.color: pickerStyle.edge
    // Clip results while the card expands.
    clip: true

    PickerStyle {
        id: pickerStyle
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
        const next = ((from + delta) % results.length + results.length) % results.length;
        const adjacent = Math.abs(from - next) === 1 && from + delta === next;
        const slide = adjacent && appsMode && !emojiEnabled && animationsEnabled && keyboardSelection && !invertSelection && linearList.currentItem;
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
            const inset = Math.min(pickerStyle.listFadeSize, Math.max(0, (list.height - height) / 2));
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
        }
    }

    // Observe the stable outer item rather than delegates that move as the
    // list filters/scrolls. This handler doesn't consume clicks or wheel input.
    HoverHandler {
        id: pointer
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        blocking: false
        onHoveredChanged: root.pointerPositionKnown = false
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
    FontMetrics {
        id: descriptionMetrics
        font.family: pickerStyle.fontFamily
        font.pixelSize: pickerStyle.descriptionSize
    }
    FontMetrics {
        id: calculationMetrics
        font.family: pickerStyle.technicalFontFamily
        font.pixelSize: pickerStyle.primarySize
    }

    Column {
        id: contents
        width: parent.width

        Rectangle {
            objectName: "searchContainer"
            width: parent.width
            height: root.searchHeight
            color: "transparent"
            border.width: 0

            Item {
                objectName: "searchIcon"
                opacity: root.appsMode ? 0.85 : 0.5
                x: pickerStyle.textInset
                anchors.verticalCenter: parent.verticalCenter
                width: pickerStyle.iconSize
                height: pickerStyle.iconSize

                Shape {
                    visible: !modeIcon.visible && !root.emojiEnabled && !root.clipboardEnabled
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: pickerStyle.secondary
                        strokeWidth: 1.8
                        capStyle: ShapePath.RoundCap
                        fillColor: "transparent"
                        // Center the combined lens and handle, not just the lens.
                        PathSvg { path: "M14 8 A6 6 0 1 1 2 8 A6 6 0 1 1 14 8 Z M12.25 12.25 L18 18" }
                    }
                }
                Text {
                    id: modeIcon
                    objectName: "activeModeIcon"
                    anchors.centerIn: parent
                    visible: root.appsMode && !root.suggestingModes && !root.emojiEnabled && !root.clipboardEnabled && root.modeInfo && root.modeInfo.mode !== "auto"
                    text: root.modeInfo ? root.modeInfo.iconGlyph : ""
                    font.family: pickerStyle.technicalFontFamily
                    font.pixelSize: pickerStyle.modeGlyphSize
                    color: pickerStyle.secondary
                }
                Text {
                    objectName: "emojiModeIcon"
                    anchors.centerIn: parent
                    visible: root.emojiEnabled
                    text: "󰞅"
                    font.family: pickerStyle.technicalFontFamily
                    font.pixelSize: pickerStyle.modeGlyphSize
                    color: pickerStyle.secondary
                }
                Text {
                    objectName: "clipboardModeIcon"
                    anchors.centerIn: parent
                    visible: root.clipboardEnabled
                    text: "󰅌"
                    font.family: pickerStyle.technicalFontFamily
                    font.pixelSize: pickerStyle.modeGlyphSize
                    color: pickerStyle.secondary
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
                font.family: pickerStyle.fontFamily
                font.pixelSize: pickerStyle.querySize
                font.weight: root.appsMode ? Font.Medium : Font.Bold
                color: pickerStyle.foreground
                selectionColor: root.borderColor
                selectedTextColor: root.baseColor
                clip: true
                focus: true
                selectByMouse: true
                Accessible.name: root.emojiEnabled ? "Emoji" : root.clipboardEnabled ? "Clipboard history" : root.request.prompt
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
                    text: root.appsMode && root.modeInfo && root.modeInfo.mode !== "auto" ? root.modeInfo.detail + "…" : root.request.prompt
                    textFormat: Text.PlainText
                    font: search.font
                    color: pickerStyle.secondary
                    opacity: 0.5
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
                anchors.bottom: parent.bottom
                x: pickerStyle.textInset
                width: parent.width - pickerStyle.textInset * 2
                height: 1
                visible: !root.searchIdle
                color: pickerStyle.separator
            }
        }

        Item {
            width: parent.width
            // Lay out against the committed window size, not the requested
            // size, so content and border shrink in the same rendered frame.
            height: root.request.inputOnly || root.searchIdle ? 0 : Math.max(0, root.height - root.searchHeight - pickerStyle.footerHeight)
            visible: !root.request.inputOnly && !root.searchIdle

            ListView {
                id: linearList
                objectName: "results"
                anchors.fill: parent
                // Scroll the end padding with the rows so the mask reaches
                // the search divider and card edge, not the inset rectangle.
                anchors.leftMargin: pickerStyle.resultInset
                anchors.rightMargin: pickerStyle.resultInset
                anchors.topMargin: root.appsMode ? 0 : pickerStyle.resultInset
                anchors.bottomMargin: anchors.topMargin
                topMargin: root.appsMode ? pickerStyle.resultInset : 0
                bottomMargin: topMargin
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
                    readonly property real targetY: linearList.currentItem ? linearList.currentItem.y + linearList.currentItem.height - height : 0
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
                    width: linearList.width
                    height: root.rowHeight
                    visible: root.appsMode && root.keyboardSelection && !root.invertSelection && linearList.currentItem !== null
                    opacity: progress < 1 ? 1 : 0
                    radius: pickerStyle.innerRadius
                    color: pickerStyle.listSelection
                    border.width: 1
                    border.color: pickerStyle.listSelectionOutline
                    Accessible.ignored: true
                    readonly property bool motionEnabled: root.animationsEnabled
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
                layer.enabled: root.listEdgeFade && height > 0 && touchpadScroll.maximumY > touchpadScroll.minimumY && GraphicsInfo.api !== GraphicsInfo.Software
                layer.effect: Shared.ListEdgeFade {
                    objectName: "listEdgeFade"
                    fadeSize: pickerStyle.listFadeSize
                    // Losing only the end padding doesn't hide a result.
                    fadeTop: linearList.contentY > linearList.originY + 0.5
                    fadeBottom: linearList.contentY + linearList.height < linearList.originY + linearList.contentHeight - 0.5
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

                    Rectangle {
                        objectName: "fileBoundary"
                        visible: row.index === root.fileBoundaryIndex
                        y: pickerStyle.fileBoundaryPadding
                        x: pickerStyle.rowInset
                        width: parent.width - 2 * x
                        height: 1
                        color: pickerStyle.separator
                    }

                    Rectangle {
                        id: rowBackground
                        visible: !keyboardHighlight.visible || keyboardHighlight.progress === 1
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: root.rowHeight
                        color: root.invertSelection ? (row.selected ? pickerStyle.selection : "transparent") : pointerMotion.mix("transparent", pickerStyle.listSelection, pickerStyle.listPressedSelection)
                        radius: pickerStyle.innerRadius
                        border.width: root.appsMode && !root.invertSelection ? 1 : 0
                        border.color: pointerMotion.mix("transparent", pickerStyle.listSelectionOutline, pickerStyle.listSelectionOutline)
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
                        width: row.hasThumbnail ? pickerStyle.thumbnailWidth : pickerStyle.iconSize
                        height: row.hasThumbnail ? pickerStyle.thumbnailHeight : pickerStyle.iconSize
                        sourceSize.width: width * Screen.devicePixelRatio
                        sourceSize.height: height * Screen.devicePixelRatio
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        cache: !row.hasThumbnail
                        visible: root.appsMode && !row.modelData.iconGlyph && status === Image.Ready
                        source: root.appsMode ? (row.hasThumbnail ? row.thumbnailSource : row.modelData.iconSource || "") : ""
                    }

                    Rectangle {
                        objectName: "fileIconBadge"
                        anchors.right: appIcon.right
                        anchors.bottom: appIcon.bottom
                        anchors.rightMargin: -2
                        anchors.bottomMargin: -2
                        width: pickerStyle.badgeSize
                        height: width
                        radius: 3
                        color: pickerStyle.base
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
                        visible: root.appsMode && (!!row.modelData.iconGlyph || appIcon.status !== Image.Ready)
                        Accessible.ignored: true
                        text: row.modelData.iconGlyph || "◇"
                        font.family: pickerStyle.technicalFontFamily
                        font.pixelSize: pickerStyle.glyphSize
                        font.bold: true
                        color: row.selected && root.invertSelection ? pickerStyle.selectionText : pickerStyle.secondary
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: root.appsMode ? pickerStyle.rowInset + appIcon.width + pickerStyle.iconGap : pickerStyle.rowInset
                        anchors.rightMargin: pickerStyle.rowInset
                        anchors.verticalCenter: rowBackground.verticalCenter
                        spacing: pickerStyle.detailSpacing

                        Text {
                            objectName: "resultLabel"
                            readonly property bool highlight: row.modelData.kind === "file" && !row.modelData.contentMatch && !(row.selected && root.invertSelection)
                            Accessible.ignored: true
                            width: parent.width
                            text: highlight ? SearchResults.highlightedFilename(row.modelData.text, root.effectiveQuery, pickerStyle.inkForMatch) : row.modelData.text
                            textFormat: highlight ? Text.StyledText : Text.PlainText
                            font.family: row.modelData.kind === "calculation" ? pickerStyle.technicalFontFamily : pickerStyle.fontFamily
                            font.pixelSize: pickerStyle.primarySize
                            font.bold: pickerStyle.primaryBold
                            color: row.selected ? pickerStyle.selectionText : pickerStyle.primaryInk
                            elide: Text.ElideRight
                        }

                        Text {
                            objectName: "resultDetail"
                            Accessible.ignored: true
                            width: parent.width
                            visible: !!row.modelData.detail
                            text: row.modelData.detail || ""
                            textFormat: Text.PlainText
                            font: root.appsMode ? descriptionMetrics.font : detailMetrics.font
                            opacity: pickerStyle.detailOpacity
                            color: row.selected ? pickerStyle.selectionSecondary : pickerStyle.secondary
                            elide: Text.ElideMiddle
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: rowBackground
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

            Text {
                anchors.centerIn: parent
                width: Math.max(0, parent.width - pickerStyle.textInset * 2)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: root.results.length === 0
                text: root.providerMessage || (root.calculationEnabled ? "Enter a valid expression" : root.appsMode && root.route.apps && !root.route.files && root.applications.length === 0 ? "No applications" : "No results")
                textFormat: Text.PlainText
                font: root.textFont
                color: root.providerError ? pickerStyle.error : pickerStyle.secondary
            }
        }

        Item {
            objectName: "footer"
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
