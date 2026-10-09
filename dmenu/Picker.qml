pragma ComponentBehavior: Bound

import QtQuick
import "components" as Shared
import "Filter.js" as Filter
import "SearchResults.js" as SearchResults
import "SearchMode.js" as SearchMode

Rectangle {
    id: root
    required property var request
    property real listHeightLimit: request.maxHeight
    property var applications: []
    property var fileResults: []
    property string fileResultQuery: ""
    property string fileSearchStatus: "idle"
    property string selectedMode: "auto"
    property var calculationResults: []
    property string calculationQuery: ""
    property string calculationStatus: "idle"
    readonly property bool appsMode: request.apps === true
    property bool searchFirst: false
    readonly property bool searchIdle: searchFirst && appsMode && selectedMode === "auto" && effectiveQuery.trim().length === 0
    readonly property var route: SearchMode.resolve(search.text, selectedMode)
    readonly property string effectiveQuery: route.query
    readonly property bool fileSearchEnabled: appsMode && !searchIdle && route.files
    readonly property bool calculationEnabled: appsMode && !searchIdle && route.calculator
    readonly property string providerStatus: calculationEnabled ? calculationStatus : fileSearchEnabled ? fileSearchStatus : "idle"
    readonly property bool providerError: ["unavailable", "timeout", "error"].includes(providerStatus)
    readonly property var results: searchIdle ? [] : appsMode ? SearchMode.results(route, Filter.matchingApplications(applications, effectiveQuery), fileResultQuery === effectiveQuery ? fileResults : [], calculationQuery === effectiveQuery ? calculationResults : []) : Filter.matching(request.options, search.text)
    property int selectedIndex: 0
    property string selectedKey: ""
    readonly property string selectionDescription: {
        if (request.inputOnly || searchIdle)
            return "";
        const result = results[selectedIndex];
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
    readonly property alias scrollViewport: list
    // Start with DankListView's touchpad speed; keep tuning local to the picker.
    property real touchpadScrollScale: 3.5
    property real mouseWheelStep: style.mouseWheelStep
    property int mouseWheelAnimationDuration: style.mouseWheelAnimationDuration
    property alias query: search.text
    property alias invertSelection: style.invertSelection
    property alias cornerScale: style.cornerScale
    readonly property color baseColor: request.palette.base
    readonly property color textColor: style.muted
    readonly property color borderColor: request.palette.border
    readonly property color selectedColor: style.selectionText
    readonly property font textFont: Qt.font({
        family: style.fontFamily,
        pixelSize: style.primarySize,
        bold: style.primaryBold
    })
    readonly property int rowHeight: Math.max(style.rowHeight, Math.ceil(metrics.height + detailMetrics.height) + style.detailSpacing + style.rowVerticalInset * 2)
    readonly property int searchHeight: Math.max(style.searchHeight, Math.ceil(queryMetrics.height) + 20)
    readonly property int expandedFixedHeight: searchHeight + style.footerHeight + (request.inputOnly ? 0 : style.resultInset * 2)
    readonly property real requestedListHeight: request.inputOnly || searchIdle ? 0 : Math.min(listHeightLimit, Math.max(request.minHeight, Math.max(1, results.length) * rowHeight))
    readonly property int fixedHeight: searchIdle ? searchHeight : expandedFixedHeight
    signal chosen(string text)
    signal appChosen(string desktopId)
    signal fileChosen(string path)
    signal calculationChosen(string value)
    signal cancelled

    implicitWidth: request.width
    implicitHeight: fixedHeight + requestedListHeight
    color: style.surface
    radius: style.outerRadius
    border.width: 1
    border.color: style.edge
    // The footer appears before the animated card reaches its expanded height.
    clip: true

    PickerStyle {
        id: style
        palette: root.request.palette
    }

    // A recentered/resized surface can generate hover events without physical
    // pointer movement. Establish a fresh baseline after geometry changes.
    onWidthChanged: pointerPositionKnown = false
    onHeightChanged: pointerPositionKnown = false
    onXChanged: pointerPositionKnown = false
    onYChanged: pointerPositionKnown = false

    onResultsChanged: {
        if (touchpadScroll)
            touchpadScroll.stopWheel();
        const sameQuery = resultsQuery === search.text;
        const preservedIndex = sameQuery ? results.findIndex(row => SearchResults.key(row) === selectedKey) : -1;
        // Replacing ListView's JS-array model resets its viewport even when the
        // selected result survives. Providers can finish after the user scrolls.
        if (list && sameQuery && preservedIndex >= 0) {
            if (!pendingScrollRestore)
                pendingScrollRestore = {
                    query: search.text,
                    position: list.contentY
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
            list.positionViewAtBeginning();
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

    function restoreScrollPosition() {
        const pending = pendingScrollRestore;
        pendingScrollRestore = null;
        if (!pending || pending.query !== search.text)
            return;
        list.forceLayout();
        const bottom = Math.max(list.originY, list.originY + list.contentHeight - list.height);
        list.contentY = Math.max(list.originY, Math.min(bottom, pending.position));
    }

    function moveSelection(delta) {
        keyboardSelection = true;
        stopScrolling();
        if (!results.length)
            return;
        selectedIndex = (selectedIndex + delta + results.length) % results.length;
    }

    function resetForOpen() {
        stopScrolling();
        search.text = "";
        keyboardSelection = true;
        pointerPositionKnown = false;
        selectedIndex = 0;
        list.positionViewAtBeginning();
        focusSearch();
    }

    function focusSearch() {
        search.forceActiveFocus();
    }

    function acceptSelection() {
        if (request.inputOnly)
            chosen(search.text);
        else if (results.length) {
            if (appsMode) {
                if (results[selectedIndex].kind === "calculation")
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
        keyboardSelection = true;
        stopScrolling();
        if (!results.length)
            return;
        const pageRows = Math.max(1, Math.floor(list.height / rowHeight));
        selectedIndex = Math.max(0, Math.min(results.length - 1, selectedIndex + direction * pageRows));
        list.positionViewAtIndex(selectedIndex, ListView.Beginning);
    }

    function pointerMoved(position) {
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
        if (touchpadScroll)
            touchpadScroll.stop();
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
            flickable: list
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
        font.family: style.technicalFontFamily
        font.pixelSize: style.secondarySize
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
                opacity: 0.5
                x: style.textInset
                anchors.verticalCenter: parent.verticalCenter
                width: style.iconSize
                height: style.iconSize

                Rectangle {
                    x: 1.5
                    y: 1.5
                    width: 15
                    height: 15
                    radius: 7.5
                    color: "transparent"
                    border.width: 2.5
                    border.color: style.secondary
                    antialiasing: true
                }
                Rectangle {
                    x: 15.5
                    y: 14.25
                    width: 9
                    height: 2.5
                    rotation: 45
                    transformOrigin: Item.Left
                    color: style.secondary
                    antialiasing: true
                }
            }

            TextInput {
                id: search
                objectName: "search"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: style.labelInset
                anchors.rightMargin: style.textInset
                height: Math.ceil(queryMetrics.height) + 4
                verticalAlignment: TextInput.AlignVCenter
                font.family: style.fontFamily
                font.pixelSize: style.querySize
                font.bold: style.primaryBold
                color: style.foreground
                selectionColor: root.borderColor
                selectedTextColor: root.baseColor
                clip: true
                focus: true
                selectByMouse: true
                Accessible.name: root.request.prompt
                Accessible.searchEdit: !root.request.inputOnly
                Accessible.description: root.request.inputOnly ? "Enter accepts typed text. Escape cancels." : "Up and Down or Tab and Shift+Tab select a result. Page Up and Page Down move by a page. Enter activates. Escape cancels." + (root.selectionDescription ? " " + root.selectionDescription : "")
                onAccepted: root.acceptSelection()
                Keys.onEscapePressed: root.cancelled()
                Keys.onDownPressed: root.moveSelection(1)
                Keys.onUpPressed: root.moveSelection(-1)
                Keys.onTabPressed: root.moveSelection(1)
                Keys.onBacktabPressed: root.moveSelection(-1)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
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
                    text: root.request.prompt
                    textFormat: Text.PlainText
                    font: search.font
                    color: style.secondary
                    opacity: 0.5
                    elide: Text.ElideRight
                    Accessible.ignored: true
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                x: style.textInset
                width: parent.width - style.textInset * 2
                height: 1
                visible: !root.searchIdle
                color: style.separator
            }
        }

        Item {
            width: parent.width
            // Lay out against the committed window size, not the requested
            // size, so content and border shrink in the same rendered frame.
            height: root.request.inputOnly || root.searchIdle ? 0 : Math.max(0, root.height - root.searchHeight - style.footerHeight)
            visible: !root.request.inputOnly && !root.searchIdle

            ListView {
                id: list
                objectName: "results"
                anchors.fill: parent
                anchors.margins: style.resultInset
                clip: true
                model: root.results
                currentIndex: root.selectedIndex
                Accessible.role: Accessible.List
                Accessible.name: "Results"
                boundsBehavior: Flickable.StopAtBounds
                TouchpadScrollController {
                    id: touchpadScroll
                    objectName: "touchpadScrollController"
                    flickable: list
                    speed: root.touchpadScrollScale
                    wheelStep: root.mouseWheelStep
                    wheelAnimationDuration: root.mouseWheelAnimationDuration
                    enabled: root.touchpadMomentum && list.visible && list.enabled && root.visible
                }
                // Pointer handlers dispatch in reverse declaration order. Trace
                // before the touchpad controller accepts its pixel gestures.
                WheelTrace {
                    boundary: "list"
                    enabled: root.scrollTrace
                    flickable: list
                }
                // Fade only overflowing edges. End rows remain fully readable.
                layer.enabled: root.listEdgeFade && height > 0 && contentHeight > height && GraphicsInfo.api !== GraphicsInfo.Software
                layer.effect: ListEdgeFade {
                    objectName: "listEdgeFade"
                    fadeSize: style.listFadeSize
                    fadeTop: list.contentY > list.originY + 0.5
                    fadeBottom: list.contentY < list.originY + list.contentHeight - list.height - 0.5
                }
                onCurrentIndexChanged: {
                    if (root.keyboardSelection)
                        positionViewAtIndex(currentIndex, ListView.Contain);
                }

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    objectName: "resultRow" + index
                    readonly property bool selected: index === root.selectedIndex
                    width: list.width
                    height: root.rowHeight
                    color: root.invertSelection ? (selected ? style.selection : "transparent") : pointerMotion.mix("transparent", style.selection, style.pressedSelection)
                    radius: style.innerRadius
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.text
                    Accessible.description: modelData.detail || ""
                    Accessible.selectable: true
                    Accessible.selected: selected
                    Accessible.onPressAction: root.activateResult(index)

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
                        anchors.left: parent.left
                        anchors.leftMargin: style.rowInset
                        anchors.verticalCenter: parent.verticalCenter
                        width: style.iconSize
                        height: style.iconSize
                        sourceSize.width: width * Screen.devicePixelRatio
                        sourceSize.height: height * Screen.devicePixelRatio
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: root.appsMode && status === Image.Ready
                        source: root.appsMode ? row.modelData.iconSource : ""
                    }

                    Text {
                        anchors.centerIn: appIcon
                        visible: root.appsMode && appIcon.status !== Image.Ready
                        Accessible.ignored: true
                        text: "◇"
                        font: root.textFont
                        color: row.selected && root.invertSelection ? style.selectionText : style.secondary
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: root.appsMode ? style.rowInset + style.iconSize + style.rowInset : style.rowInset
                        anchors.rightMargin: style.rowInset
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: style.detailSpacing

                        Text {
                            objectName: "resultLabel"
                            Accessible.ignored: true
                            width: parent.width
                            text: row.modelData.text
                            textFormat: Text.PlainText
                            font.family: row.modelData.kind === "calculation" ? style.technicalFontFamily : style.fontFamily
                            font.pixelSize: style.primarySize
                            font.bold: style.primaryBold
                            color: row.selected ? style.selectionText : style.muted
                            elide: Text.ElideRight
                        }

                        Text {
                            objectName: "resultDetail"
                            Accessible.ignored: true
                            width: parent.width
                            visible: !!row.modelData.detail
                            text: row.modelData.detail || ""
                            textFormat: Text.PlainText
                            font.family: style.technicalFontFamily
                            font.pixelSize: style.secondarySize
                            color: row.selected ? style.selectionSecondary : style.secondary
                            elide: Text.ElideMiddle
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        onPressed: root.stopScrolling()
                        onClicked: root.activateResult(row.index)
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                width: Math.max(0, parent.width - style.textInset * 2)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: root.results.length === 0
                text: root.calculationEnabled ? (root.calculationStatus === "searching" ? "Calculating…" : "Enter a valid expression") : root.appsMode && root.route.apps && !root.route.files && root.applications.length === 0 ? "No applications" : "No results"
                font: root.textFont
                color: style.secondary
            }
        }

        Item {
            objectName: "footer"
            width: parent.width
            visible: !root.searchIdle
            height: visible ? style.footerHeight : 0
            opacity: root.providerError ? 0.5 : 0.25
            Rectangle {
                x: style.textInset
                width: parent.width - style.textInset * 2
                height: 1
                color: root.borderColor
                opacity: 0.3
            }
            Text {
                objectName: "providerStatus"
                x: style.textInset
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - style.textInset * 2 - (actionHint.visible ? actionHint.width + style.rowInset : 0))
                elide: Text.ElideRight
                text: root.calculationEnabled ? (root.providerStatus === "searching" ? "calculating…" : root.providerStatus === "unavailable" ? "calculator unavailable · check Numbat" : root.providerStatus === "timeout" ? "calculation timed out" : root.providerStatus === "error" ? "calculator failed · see launcher logs" : "esc cancel") : root.providerStatus === "searching" ? "searching files…" : root.providerStatus === "unavailable" ? "file search unavailable · start LocalSearch" : root.providerStatus === "timeout" ? "file search timed out" : root.providerStatus === "error" ? "file search failed · see launcher logs" : "esc cancel"
                font.family: style.fontFamily
                font.pixelSize: style.hintSize
                color: root.providerError ? style.error : style.secondary
            }
            Text {
                id: actionHint
                objectName: "actionHint"
                anchors.right: parent.right
                anchors.rightMargin: style.textInset
                anchors.verticalCenter: parent.verticalCenter
                visible: (root.request.inputOnly || root.results.length > 0) && parent.width >= 280
                text: root.request.inputOnly ? "enter accept" : root.calculationEnabled ? "enter copy" : root.appsMode ? (root.results[root.selectedIndex] && root.results[root.selectedIndex].kind === "file" ? "enter open" : "enter launch") : "enter select"
                font.family: style.technicalFontFamily
                font.pixelSize: style.hintSize
                color: style.secondary
            }
        }
    }
}
