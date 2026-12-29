pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls
import Quickshell
import "components"
import "components/PanelStyle.js" as Style
import "NotificationFrame.js" as Frame
import "NotificationSwipe.js" as Swipe
import "Notifications.js" as Rules

Item {
    id: root
    property var entry: ({})
    property real sizeBoost: 1
    property bool animationsEnabled: true
    property bool freezeZone: false
    property bool interactive: true
    property bool embedded: false
    property var adwaita: null
    property bool historyCard: false
    property bool roundHistoryTop: true
    property bool roundHistoryBottom: true
    readonly property bool liveAdwaita: !embedded && !!adwaita
    readonly property color foreground: adwaita?.foreground ?? PopupStyle.foreground
    readonly property color secondary: liveAdwaita && adwaita ? Qt.tint(adwaita.surface, adwaita.ink(0.72)) : adwaita?.secondary ?? PopupStyle.secondary
    // Use opaque RGB for SVG paint; QML's alpha-first hex is not CSS alpha hex.
    readonly property color artworkInk: adwaita ? Qt.tint(adwaita.surface, adwaita.ink(0.75)) : PopupStyle.foreground
    readonly property real frameRadius: embedded ? (historyCard ? adwaita?.groupRadius ?? 0 : 0) : (adwaita?.frameRadius ?? 8) * sizeBoost
    readonly property color frameFill: historyCard ? adwaita?.ink(adwaita.light ? 0.06 : 0.08) ?? "transparent"
        : embedded ? "transparent" : adwaita?.surface ?? PopupStyle.notificationSurface
    readonly property color frameEdge: liveAdwaita && adwaita ? adwaita.ink(0.12) : PopupStyle.osdEdge
    // History can disclose a source stack without changing explicit commands.
    property bool disclosureOnClick: false
    property bool dismissOnClick: true
    property bool bodyExpanded: false
    property real bodyRevealAmount: 0
    property bool bodyRevealFrozen: false
    property bool bodyReady: false
    property bool bodyRetargeting: false
    readonly property bool bodyAnimating: bodyRetargeting || bodyRevealMotion.running
    readonly property bool bodyDisclosureActive: bodyExpanded || bodyRevealAmount > 0
    // Zero lets history use its own scrolling viewport. Live hosts supply space.
    property real expandedHeightLimit: 0
    property bool frozen: false
    property Item popupHost: root
    property real heldHeight: 0
    property real swipeOffset: 0
    property real catchOffset: 0
    property real releaseVelocity: 0
    property bool wheelSwiping: false
    property bool snapshotPaint: false
    // The host supplies native DPR and the resting, surface-local card origin.
    property real frameDevicePixelRatio: 0
    property point frameOrigin: Qt.point(x, y)
    property bool frameAlignmentMoving: false
    property point frameOffset: Qt.point(0, 0)
    Binding {
        target: root
        property: "frameOffset"
        when: !root.frameAlignmentMoving && !root.snapshotPaint
        restoreMode: Binding.RestoreNone
        value: {
            const offset = Frame.offset(root.frameOrigin, root.sizeBoost, root.frameDevicePixelRatio);
            return Qt.point(offset.x, offset.y);
        }
    }
    property real trailingLaneWidth: 35.2 * sizeBoost
    property bool showDismiss: untilDismissed || freezeZone
    property Component trailingComponent: null
    readonly property alias actionRow: actionRow
    readonly property alias overflowControl: overflow
    readonly property alias dismissControl: dismissButton
    readonly property alias expandControl: bodyExpand
    readonly property alias bodyViewport: bodyView
    readonly property bool bodyScrollHovered: bodyView.interactive && bodyHover.hovered
    readonly property bool canExpandBody: !!body && collapsedBody.truncated
    property real wheelLastTime: 0
    property double lastMotionTime: 0
    readonly property bool pressing: pressPoint.active || drag.active || wheelSwiping
    readonly property bool hovered: hover.hovered && interactive && visible
    readonly property bool menuOpen: overflow.opened
    readonly property bool untilDismissed: entry.urgency === 2 || entry.expireTimeout === 0
    property var presentedActions: entry.actions
    property var actions: []
    readonly property bool hasDefault: (entry.actions || []).some(action => action.identifier === "default") && !readOnly
    readonly property bool readOnly: !snapshotPaint && !(entry.members || []).length
    readonly property string originalSummary: String(entry.summary || "")
    readonly property var lifted: /^([\uE000-\uF8FF]|[\uDB80-\uDBBF][\uDC00-\uDFFF]) {4}(.*)$/.exec(originalSummary)
    readonly property string summary: lifted ? lifted[2] : originalSummary
    readonly property string body: String(entry.plainBody ?? entry.body ?? "").replace(/^ {6}/gm, "")
    readonly property string bodyMarkup: String(entry.safeBody ?? body).replace(/^ {6}/gm, "")
    property var resolveIcon: name => name
    property var electronApps: []
    readonly property string notificationIcon: Rules.notificationIcon(entry, electronApps)
    readonly property string primaryArtwork: resolveIcon(notificationIcon, entry.desktopEntry || "")
    readonly property var artworkSources: [primaryArtwork, resolveIcon(entry.appIcon || "", entry.desktopEntry || ""), resolveIcon("", entry.desktopEntry || "")].filter((source, index, sources) => source && sources.indexOf(source) === index)
    property int artworkIndex: 0
    readonly property string artworkSource: artworkSources[artworkIndex] || ""
    // Read image and icon from the same entry, before derived bindings settle.
    readonly property string previewSource: Rules.previewImage(entry.image, Rules.notificationIcon(entry, electronApps), artworkSource)
    readonly property real imageDevicePixelRatio: QsWindow.window?.devicePixelRatio ?? Screen.devicePixelRatio
    onArtworkSourcesChanged: artworkIndex = 0
    readonly property real readingLeft: 50.6 * sizeBoost
    readonly property real readingRight: 17.05 * sizeBoost
    readonly property real progressFraction: Math.max(0, Math.min(100, Number(entry.hints?.value) || 0)) / 100
    readonly property bool hasExtra: !!body || !!previewSource || (actions.length > 0 && !readOnly)
    readonly property real contentBottomInset: actions.length && !readOnly ? 4.4 * sizeBoost : summaryLabel.y
    readonly property real naturalHeight: hasExtra ? Math.max(44 * sizeBoost, contents.y + contents.height + contentBottomInset) : 44 * sizeBoost
    readonly property Item dropdownSurface: overflow.dropdownSurface
    readonly property Item paintedItem: paint
    readonly property font messageFont: summaryLabel.font
    readonly property real actionWidthLimit: (width - readingLeft - readingRight - 4 * sizeBoost) / 2
    signal dismissed
    signal invoked(string identifier)
    signal disclosureRequested
    signal swipeCommitted

    implicitWidth: Style.notificationCardWidth * sizeBoost
    implicitHeight: naturalHeight
    width: implicitWidth
    height: frozen && heldHeight > 0 ? heldHeight : naturalHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: [entry.appName || "", summary, body].filter(Boolean).join(". ")
    Accessible.description: summary + (body ? "\n" + body : "")

    function scalableImage(source) {
        const url = source.toString();
        return url.startsWith("image://")
            || /^data:(?:image\/svg\+xml|application\/pdf)[;,]/i.test(url)
            || /\.(?:svgz?|pdf)(?:[?#]|$)/i.test(url);
    }

    function imageRequestSize(source, logicalWidth, logicalHeight) {
        // Qt Quick applies window DPR itself for providers and scalable images.
        const scale = scalableImage(source) ? 1 : imageDevicePixelRatio;
        return Qt.size(Math.max(1, Math.ceil(logicalWidth * scale)), Math.max(1, Math.ceil(logicalHeight * scale)));
    }

    function syncActions() {
        if (menuOpen)
            closeDropdown();
        actions = (presentedActions || []).filter(action => String(action.text || "").trim().length > 0 && (action.identifier !== "default" || action.text !== "default"));
    }
    function invokeAction(action) {
        if (interactive && !readOnly && actions.includes(action))
            invoked(action.identifier);
    }
    function nonBodyHeight() {
        let extra = 0;
        if (previewSource)
            extra += previewSlot.height + contents.spacing;
        if (actions.length && !readOnly)
            extra += root.actionRow.height + contents.spacing;
        return contents.y + extra + contentBottomInset;
    }
    function bodyHeightLimit(limit = expandedHeightLimit) {
        return Math.max(2 * bodyMetrics.height, limit - nonBodyHeight());
    }
    function heightForExpandedLimit(limit) {
        if (!bodyDisclosureActive || !body || limit <= 0)
            return naturalHeight;
        const expanded = Math.min(bodyLabel.height, bodyHeightLimit(limit));
        return Math.max(44 * sizeBoost, nonBodyHeight() + bodyPreview.height + (expanded - bodyPreview.height) * bodyRevealAmount);
    }
    function freezeBodyDisclosure() {
        const amount = bodyRevealAmount;
        bodyRevealFrozen = true;
        bodyRevealMotion.stop();
        bodyRevealAmount = amount;
    }
    function animateBodyDisclosure() {
        if (bodyRevealFrozen)
            return;
        const target = bodyExpanded ? 1 : 0;
        if (!bodyReady) {
            bodyRevealAmount = target;
            return;
        }
        // Keep the host's layout hold through a synchronous reversal.
        bodyRetargeting = true;
        bodyRevealMotion.stop();
        if (animationsEnabled && !snapshotPaint) {
            bodyRevealMotion.from = bodyRevealAmount;
            bodyRevealMotion.to = target;
            bodyRevealMotion.start();
        } else {
            bodyRevealAmount = target;
        }
        bodyRetargeting = false;
    }
    onBodyExpandedChanged: {
        if (!bodyExpanded)
            bodyView.contentY = 0;
        animateBodyDisclosure();
    }
    onPresentedActionsChanged: syncActions()
    Component.onCompleted: {
        syncActions();
        bodyRevealAmount = bodyExpanded ? 1 : 0;
        bodyReady = true;
    }
    NumberAnimation {
        id: bodyRevealMotion
        target: root
        property: "bodyRevealAmount"
        duration: Style.disclosureMotionDuration
        easing.type: Easing.InOutCubic
    }

    function projectedEnd(offset, velocity) {
        return Swipe.projectedEnd(offset, velocity);
    }
    function stopSwipeMotion() {
        wheelRelease.stop();
        wheelSwiping = false;
        settle.stop();
    }
    function beginSwipe() {
        stopSwipeMotion();
        catchOffset = swipeOffset;
        releaseVelocity = 0;
        wheelLastTime = 0;
        lastMotionTime = Date.now();
    }
    function closeDropdown() {
        overflow.closeDropdown();
    }
    function swipeWheel(event, now = Date.now()) {
        if (Math.abs(event.pixelDelta.x) <= Math.abs(event.pixelDelta.y) && (event.phase !== Qt.ScrollEnd || !wheelSwiping)) {
            event.accepted = false;
            return;
        }
        if (event.phase === Qt.ScrollBegin || (!wheelSwiping && event.phase !== Qt.ScrollEnd))
            beginSwipe();
        if (event.phase !== Qt.ScrollEnd) {
            wheelSwiping = true;
            releaseVelocity = wheelLastTime > 0 ? event.pixelDelta.x * 1000 / Math.max(1, now - wheelLastTime) : 0;
            wheelLastTime = now;
            wheelRelease.restart();
        }
        swipeOffset = Math.max(0, swipeOffset + event.pixelDelta.x);
        if (event.phase === Qt.ScrollEnd)
            finishWheelSwipe(now);
    }
    function finishWheelSwipe(now = Date.now()) {
        wheelRelease.stop();
        if (!wheelSwiping)
            return;
        const velocity = Swipe.recentVelocity(releaseVelocity, wheelLastTime, now);
        wheelSwiping = false;
        wheelLastTime = 0;
        releaseSwipe(velocity);
    }
    function releaseSwipe(velocity) {
        if (Swipe.shouldDismiss(swipeOffset, velocity, width)) {
            swipeCommitted();
            dismissed();
            return true;
        }
        settle.stop();
        if (animationsEnabled) {
            settle.from = swipeOffset;
            settle.to = 0;
            settle.start();
        } else {
            swipeOffset = 0;
        }
        return false;
    }
    onAnimationsEnabledChanged: if (!animationsEnabled) {
        settle.stop();
        swipeOffset = 0;
        if (!bodyRevealFrozen) {
            bodyRetargeting = true;
            bodyRevealMotion.stop();
            bodyRevealAmount = bodyExpanded ? 1 : 0;
            bodyRetargeting = false;
        }
    }
    // A phased gesture can lose ScrollEnd when the pointer leaves the card.
    Timer {
        id: wheelRelease
        interval: 200
        onTriggered: root.finishWheelSwipe()
    }
    NumberAnimation {
        id: settle
        objectName: "notificationSettle"
        target: root
        property: "swipeOffset"
        duration: Style.settleMotionDuration
        easing.type: Easing.OutCubic
    }
    FloatShadow {
        objectName: "notificationShadow"
        visible: !root.embedded
        x: root.swipeOffset + root.frameOffset.x
        y: root.frameOffset.y
        width: root.width
        height: root.height
        radius: root.frameRadius
    }
    // Keep the fractional frame's antialiasing outside the tight content clip.
    Rectangle {
        id: frame
        objectName: "notificationFrame"
        x: root.swipeOffset + root.frameOffset.x
        y: root.frameOffset.y
        width: root.width
        height: root.height
        radius: root.frameRadius
        topLeftRadius: root.roundHistoryTop ? radius : 0
        topRightRadius: topLeftRadius
        bottomLeftRadius: root.roundHistoryBottom ? radius : 0
        bottomRightRadius: bottomLeftRadius
        color: root.frameFill
        border.width: root.embedded ? 0 : Style.osdBorderWidth
        border.color: root.frameEdge
        Rectangle {
            visible: root.historyCard && !root.roundHistoryTop
            width: parent.width
            height: 1
            color: root.adwaita?.separator ?? PopupStyle.popupEdge
        }
        // Reveal the card silhouette, not a second pill with a rounded leading edge.
        Item {
            objectName: "notificationProgress"
            x: frame.border.width
            y: frame.border.width
            width: Math.max(0, frame.width - 2 * x) * root.progressFraction
            height: Math.max(0, frame.height - 2 * y)
            visible: root.progressFraction > 0
            clip: true
            Rectangle {
                objectName: "notificationProgressFill"
                width: Math.max(0, frame.width - 2 * frame.border.width)
                height: parent.height
                radius: Math.max(0, frame.radius - frame.border.width)
                color: PopupStyle.translucent(PopupStyle.accentInk, PopupStyle.light ? 0.14 : 0.16)
            }
        }
    }
    Item {
        id: paint
        x: root.swipeOffset + root.frameOffset.x
        y: root.frameOffset.y
        width: root.width
        height: root.height
        clip: true
        Item {
            id: artworkSlot
            // Share the summary/dismiss header centre, independent of body height.
            x: (13.2 + 24.2 / 2) * root.sizeBoost - width / 2
            y: (44 * root.sizeBoost - height) / 2
            width: (root.liveAdwaita ? 22 : 20) * root.sizeBoost
            height: width
            Image {
                id: artwork
                objectName: "notificationArtwork"
                readonly property bool scalable: root.scalableImage(source)
                readonly property real aspect: implicitWidth > 0 && implicitHeight > 0 ? implicitWidth / implicitHeight : 1
                anchors.centerIn: parent
                width: scalable ? artworkSlot.width : Math.min(artworkSlot.width, artworkSlot.height * aspect)
                height: scalable ? artworkSlot.height : Math.min(artworkSlot.height, artworkSlot.width / aspect)
                source: root.artworkSource
                sourceSize: root.imageRequestSize(source, artworkSlot.width, artworkSlot.height)
                // Qt uses the larger decode scale for PreserveAspectFit. Fit raster geometry ourselves.
                fillMode: scalable ? Image.PreserveAspectFit : Image.Stretch
                mipmap: true
                onStatusChanged: if (status === Image.Error) {
                    // A cached failure can arrive while source is still evaluating.
                    Qt.callLater(() => {
                        if (artwork.status === Image.Error && root.artworkIndex + 1 < root.artworkSources.length)
                            root.artworkIndex++;
                    });
                }
            }
        }
        Text {
            objectName: "notificationArtworkGlyph"
            visible: !!root.lifted && (!artwork.source.toString() || artwork.status === Image.Error)
            x: artworkSlot.x
            y: artworkSlot.y
            width: artworkSlot.width
            height: artworkSlot.height
            text: root.lifted ? root.lifted[1] : ""
            color: root.foreground
            font.family: PopupStyle.monospaceFontFamily
            font.pixelSize: artworkSlot.width / 1.1
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        // Use the same cached SVG path as the bell. The software Shape
        // renderer can leave old strokes outside a scrolling viewport.
        Image {
            objectName: "notificationArtworkFallback"
            x: artworkSlot.x
            y: artworkSlot.y
            width: artworkSlot.width
            height: artworkSlot.height
            visible: !root.lifted && (!artwork.source.toString() || artwork.status === Image.Error)
            sourceSize: root.imageRequestSize(source, width, height)
            source: visible ? "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 22 22"><path stroke="' + root.artworkInk + '" stroke-width="1.5" fill="none" d="M11 2 A9 9 0 1 1 10.99 2 M11 6 V12 M11 15 V17"/></svg>') : ""
        }
        Text {
            id: summaryLabel
            font.family: PopupStyle.fontFamily
            objectName: "notificationSummary"
            x: root.readingLeft
            y: (44 * root.sizeBoost - height) / 2
            width: root.width - x - root.readingRight - root.trailingLaneWidth - repeatLabel.width
            text: root.summary
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.adwaita ? root.foreground : root.hasDefault || root.disclosureOnClick
                ? summaryMotion.mix(PopupStyle.foreground, PopupStyle.quietHoverText, PopupStyle.quietPressedText) : PopupStyle.foreground
            font.pixelSize: Style.contentSize
            font.weight: root.liveAdwaita ? Font.DemiBold : Font.Normal
        }
        PointerMotion {
            id: summaryMotion
            animationsEnabled: root.animationsEnabled
            interactive: (root.hasDefault || root.disclosureOnClick) && root.interactive
            hovered: root.hovered
            pressed: cardMouse.pressed
        }
        Text {
            id: repeatLabel
            font.family: PopupStyle.fontFamily
            objectName: "notificationRepeat"
            x: summaryLabel.x + summaryLabel.width
            y: summaryLabel.y
            width: root.entry.count > 1 ? repeatMetrics.advanceWidth + 4 * root.sizeBoost : 0
            text: root.entry.count > 1 ? " ×" + root.entry.count : ""
            color: root.secondary
            font.pixelSize: Style.quietSize
        }
        TextMetrics {
            id: repeatMetrics
            font: repeatLabel.font
            text: repeatLabel.text
        }
        // Measure the unreserved preview so the caret cannot make itself needed.
        Text {
            id: collapsedBody
            visible: false
            width: contents.width
            text: root.bodyMarkup
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font: bodyLabel.font
        }
        FontMetrics {
            id: bodyMetrics
            font: bodyLabel.font
        }
        Column {
            id: contents
            x: root.readingLeft
            y: summaryLabel.y + summaryLabel.height + 4 * root.sizeBoost
            width: root.width - x - root.readingRight
            spacing: 4 * root.sizeBoost
            Flickable {
                id: bodyView
                HoverHandler {
                    id: bodyHover
                    parent: bodyView
                }
                PopupEdgeFade {
                    objectName: "notificationBodyFade"
                    view: bodyView
                    enabled: bodyView.interactive
                }
                objectName: "notificationBodyViewport"
                visible: !!root.body
                width: parent.width - (root.canExpandBody ? bodyExpand.width + 6 : 0)
                readonly property real expandedHeight: root.expandedHeightLimit > 0 ? Math.min(contentHeight, root.bodyHeightLimit()) : contentHeight
                height: bodyPreview.height + (expandedHeight - bodyPreview.height) * root.bodyRevealAmount
                contentWidth: width
                contentHeight: bodyLabel.height
                interactive: root.interactive && root.bodyExpanded && !root.bodyAnimating && contentHeight > height
                acceptedButtons: Qt.NoButton
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                onHeightChanged: contentY = Math.max(0, Math.min(contentY, contentHeight - height))
                onContentHeightChanged: contentY = Math.max(0, Math.min(contentY, contentHeight - height))
                Controls.ScrollBar.vertical: PopupScrollIndicator {
                    adwaita: root.adwaita
                    view: bodyView
                    parent: paint
                    enabled: bodyView.interactive
                    anchors.top: undefined
                    anchors.bottom: undefined
                    height: bodyView.height
                    x: contents.x + bodyView.x + bodyView.width - width
                    y: contents.y + bodyView.y
                    z: 1
                }
                Item {
                    id: extraBody
                    objectName: "notificationBodyExtra"
                    width: bodyView.width
                    y: bodyPreview.height
                    height: Math.max(0, bodyLabel.height - y)
                    clip: true
                    opacity: root.bodyRevealAmount
                    Text {
                        id: bodyLabel
                        font.family: PopupStyle.fontFamily
                        objectName: "notificationBody"
                        y: -extraBody.y
                        width: bodyView.width
                        text: root.bodyMarkup
                        textFormat: root.entry.safeBody == null ? Text.PlainText : Text.StyledText
                        wrapMode: Text.Wrap
                        maximumLineCount: root.bodyDisclosureActive ? 2147483647 : 2
                        elide: root.bodyDisclosureActive ? Text.ElideNone : Text.ElideRight
                        color: root.secondary
                        font.pixelSize: Style.quietSize
                    }
                }
                Text {
                    id: bodyPreview
                    objectName: "notificationBodyPreview"
                    width: bodyView.width
                    text: root.bodyMarkup
                    textFormat: root.entry.safeBody == null ? Text.PlainText : Text.StyledText
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: root.bodyDisclosureActive ? Text.ElideNone : Text.ElideRight
                    color: root.secondary
                    font: bodyLabel.font
                }
            }
            Item {
                id: previewSlot
                readonly property real maximumHeight: 88 * root.sizeBoost
                visible: !!root.previewSource
                width: parent.width
                height: preview.y + preview.height + Style.spaceRelated * root.sizeBoost
                Image {
                    id: preview
                    objectName: "notificationImage"
                    readonly property real aspect: implicitWidth > 0 && implicitHeight > 0 ? implicitWidth / implicitHeight : 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Style.spaceGroup * root.sizeBoost
                    width: aspect > 0 ? Math.min(parent.width, height * aspect) : parent.width
                    height: Math.min(previewSlot.maximumHeight, aspect > 0 ? parent.width / aspect : previewSlot.maximumHeight)
                    source: root.previewSource
                    // Decode to the available slot, not the size inferred from the decoded image.
                    sourceSize: root.imageRequestSize(source, previewSlot.width, previewSlot.maximumHeight)
                    fillMode: root.scalableImage(source) ? Image.PreserveAspectFit : Image.Stretch
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: ShaderEffectSource {
                            sourceItem: Rectangle {
                                width: preview.width
                                height: preview.height
                                radius: Style.popupInnerRadius * root.sizeBoost
                            }
                            hideSource: true
                        }
                    }
                }
            }
            RowLayout {
                id: actionRow
                x: root.liveAdwaita ? 0 : -Style.popupQuietFeedbackOutset
                width: contents.width - x
                visible: root.actions.length > 0 && !root.readOnly
                spacing: 4 * root.sizeBoost
                Repeater {
                    model: root.actions.slice(0, root.actions.length > 2 ? 1 : 2)
                    delegate: PopupDetailCommand {
                        id: commandControl
                        adwaita: root.adwaita
                        required property var modelData
                        required property int index
                        property var presentedAction
                        Component.onCompleted: presentedAction = root.actions[index]
                        objectName: "notificationAction"
                        flat: !root.liveAdwaita
                        tier: root.liveAdwaita ? "direct" : "quiet"
                        text: modelData.text
                        Layout.preferredWidth: Math.min(root.actionWidthLimit, Math.ceil(implicitWidth))
                        font.family: summaryLabel.font.family
                        font.pixelSize: Style.quietSize
                        Layout.preferredHeight: 35.2 * root.sizeBoost
                        leftPadding: Style.popupQuietFeedbackOutset
                        rightPadding: leftPadding
                        paintVerticalInset: 4.4 * root.sizeBoost
                        paintRadius: (height - 2 * paintInsetY) / 2
                        horizontalAlignment: Text.AlignLeft
                        label.wrapMode: Text.NoWrap
                        label.elide: Text.ElideRight
                        enabled: root.interactive && !root.readOnly
                        animationsEnabled: root.animationsEnabled
                        onClicked: root.invokeAction(presentedAction)
                        PopupTooltip {
                            target: commandControl
                            host: root.popupHost
                            text: commandControl.modelData.text
                            textElided: commandControl.label.truncated
                            animationsEnabled: root.animationsEnabled
                        }
                    }
                }
                Item {
                    Layout.fillWidth: true
                    enabled: false
                }
                PopupOverflow {
                    id: overflow
                    adwaita: root.adwaita
                    objectName: "notificationOverflow"
                    visible: root.actions.length > 2
                    enabled: root.interactive && !root.readOnly
                    Layout.preferredHeight: 35.2 * root.sizeBoost
                    Layout.preferredWidth: Style.popupTrailingActionWidth
                    Layout.rightMargin: -inkInsetEnd
                    popupHost: root.popupHost
                    animationsEnabled: root.animationsEnabled
                    menuShadowEnabled: false
                    // Centre the dots themselves, independent of the font's ⋮ baseline.
                    iconComponent: Component {
                        Item {
                            width: 2
                            height: 8
                            Repeater {
                                model: 3
                                Rectangle {
                                    required property int index
                                    y: index * 3
                                    width: 2
                                    height: 2
                                    radius: 1
                                    color: overflow.label.color
                                }
                            }
                        }
                    }
                    actions: root.actions.slice(1).map(action => ({
                                objectName: "notificationAction-" + action.identifier,
                                text: action.text,
                                action: () => root.invokeAction(action)
                            }))
                }
            }
        }
        PopupIconButton {
            id: bodyExpand
            adwaita: root.adwaita
            objectName: "notificationExpand"
            x: dismissButton.x
            // Stay beside the second preview line, including while expanded.
            y: contents.y + 1.5 * bodyMetrics.height - height / 2
            width: 24
            height: width
            visible: root.canExpandBody
            enabled: root.interactive
            name: root.bodyExpanded ? qsTr("Collapse message") : qsTr("Expand message")
            Accessible.checkable: true
            Accessible.checked: root.bodyExpanded
            Accessible.description: root.bodyExpanded ? qsTr("Expanded") : qsTr("Collapsed")
            tooltipSuppressed: true
            animationsEnabled: root.animationsEnabled
            iconComponent: Component {
                Shape {
                    width: 12
                    height: 12
                    rotation: 180 * root.bodyRevealAmount
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: bodyExpand.label.color
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg {
                            path: "M2 4 L6 8 L10 4"
                        }
                    }
                }
            }
            onClicked: root.bodyExpanded = !root.bodyExpanded
        }
        HoverHandler {
            id: hover
            cursorShape: root.hasDefault || root.disclosureOnClick ? Qt.PointingHandCursor : Qt.ArrowCursor
        }
        PointHandler {
            id: pressPoint
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            enabled: root.interactive
            onActiveChanged: if (active)
                root.beginSwipe()
        }
        MouseArea {
            anchors.fill: parent
            z: 100
            enabled: root.interactive
            acceptedButtons: Qt.RightButton
            onClicked: root.dismissed()
        }
        MouseArea {
            id: cardMouse
            anchors.fill: parent
            z: -0.5
            enabled: root.interactive
            acceptedButtons: Qt.LeftButton
            property var pressedActions
            property bool pressedDisclosure: false
            onPressed: {
                pressedDisclosure = root.disclosureOnClick;
                pressedActions = root.presentedActions;
            }
            onClicked: {
                if (pressedDisclosure !== root.disclosureOnClick)
                    return;
                // Group disclosure does not depend on the card's action snapshot.
                if (pressedDisclosure) {
                    root.disclosureRequested();
                    return;
                }
                if (pressedActions !== root.presentedActions)
                    return;
                if (root.hasDefault)
                    root.invoked("default");
                else if (root.dismissOnClick)
                    root.dismissed();
            }
        }
        DragHandler {
            id: drag
            enabled: root.interactive
            target: null
            acceptedButtons: Qt.LeftButton
            yAxis.enabled: false
            grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
            onActiveChanged: {
                if (active) {
                    root.beginSwipe();
                    root.swipeOffset = Math.max(0, root.catchOffset + activeTranslation.x);
                } else
                    root.releaseSwipe(Swipe.recentVelocity(root.releaseVelocity, root.lastMotionTime, Date.now()));
            }
            onActiveTranslationChanged: if (active) {
                root.swipeOffset = Math.max(0, root.catchOffset + activeTranslation.x);
                root.releaseVelocity = centroid.velocity.x;
                root.lastMotionTime = Date.now();
            }
        }
        WheelHandler {
            id: cardWheel
            // Input stays at rest while the painted card follows the gesture.
            parent: root
            property bool consumeWheel: false
            enabled: root.interactive
            target: null
            acceptedDevices: PointerDevice.TouchPad
            orientation: Qt.Horizontal
            blocking: consumeWheel
            onWheel: event => root.swipeWheel(event)
            onActiveChanged: if (!active)
                root.finishWheelSwipe()
        }
        WheelHandler {
            // Later handlers classify first. accepted=false alone does not
            // release a blocking WheelHandler on Qt 6.11+.
            parent: root
            enabled: root.interactive
            target: null
            acceptedDevices: PointerDevice.TouchPad
            orientation: Qt.Horizontal
            blocking: false
            onWheel: event => cardWheel.consumeWheel = Math.abs(event.pixelDelta.x) > Math.abs(event.pixelDelta.y) || (event.phase === Qt.ScrollEnd && root.wheelSwiping)
        }
        PopupIconButton {
            id: dismissButton
            adwaita: root.adwaita
            objectName: "notificationDismiss"
            x: root.width - root.readingRight - (width - dismissMetrics.advanceWidth) / 2 - dismissMetrics.tightBoundingRect.x - dismissMetrics.tightBoundingRect.width
            y: (44 * root.sizeBoost - height) / 2
            width: 24
            height: width
            visible: root.showDismiss
            enabled: root.interactive
            name: qsTr("Dismiss notification")
            glyph: "×"
            kind: "dismiss"
            font.pixelSize: 16
            animationsEnabled: root.animationsEnabled
            tooltipHost: root.popupHost
            onClicked: root.dismissed()
        }
        TextMetrics {
            id: dismissMetrics
            font: dismissButton.font
            text: dismissButton.glyph
        }
        Loader {
            x: root.width - root.readingRight - width
            y: (44 * root.sizeBoost - height) / 2
            width: root.trailingLaneWidth
            sourceComponent: root.trailingComponent
        }
    }
}
