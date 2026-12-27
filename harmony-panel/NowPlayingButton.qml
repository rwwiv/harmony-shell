pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "components" as Shared
import "components/PanelStyle.js" as Style

// Bar item: album art, then "Title · Artist" with the artist in secondary text.
ModuleButton {
    id: root
    property var adwaita: null
    property var media: null
    readonly property var player: media ? media.player : null
    readonly property string title: player ? singleLine(player.trackTitle) || singleLine(media.label(player)) : ""
    readonly property string artist: player ? singleLine(player.trackArtist) : ""
    function singleLine(text) {
        return text.replace(/[\r\n\v\f\u0085\u2028\u2029]+/g, " ").trim();
    }
    signal closePopupRequested
    hint: title + (artist ? " · " + artist : "")
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: "Now playing, " + hint
    Accessible.onPressAction: popupRequested()
    Keys.onSpacePressed: popupRequested()
    Keys.onReturnPressed: popupRequested()
    Rectangle {
        anchors.fill: parent
        visible: root.activeFocus
        color: "transparent"
        border.color: root.foregroundColor
    }
    // ShellScreen width is logical; other connected screens do not affect this.
    property real screenWidth: 0
    property bool compact: screenWidth < Style.barNowPlayingExtendedMinWidth
    property bool preserveArtwork: Style.nowPlayingPreserveArtwork
    property real artworkAspectRatio: 1
    // Bind to 2 to restore fixed supersampling for the bar only.
    readonly property real artworkDecodeScale: QsWindow.window?.devicePixelRatio ?? 2
    // Reserve the lane for the requested cover, never the previous image.
    property bool hasArt: false
    readonly property bool hasContent: popupActive || (compact ? hasArt : title.length > 0)
    readonly property bool available: popupActive || (player !== null && hasContent && media.anyPlaying)
    contentComponent: Item {
        id: content
        readonly property rect layoutBounds: Qt.rect(0, 0, width, height)
        // Truncate the title before dropping the artist; drop the artist only
        // when it would leave the title shorter than barNowPlayingMinTitle.
        readonly property real budget: Style.barNowPlayingTextWidth
        readonly property bool showArtist: root.artist.length > 0 && (titleMetrics.advanceWidth + artistMetrics.advanceWidth <= budget || artistMetrics.advanceWidth <= budget - Style.barNowPlayingMinTitle)
        readonly property real titleWidth: Math.ceil(Math.min(titleMetrics.advanceWidth, showArtist ? budget - artistMetrics.advanceWidth : budget))
        readonly property real textWidth: titleWidth + (showArtist ? Math.ceil(artistMetrics.advanceWidth) : 0)
        readonly property bool artReady: artwork.status === Image.Ready && artwork.source.toString().length > 0
        readonly property bool artRequested: artwork.source.toString().length > 0 && artwork.status !== Image.Error
        readonly property real artSpan: artRequested || root.compact && root.popupActive ? art.width + (root.compact ? 0 : Style.barNowPlayingArtGap) : 0
        Binding {
            target: root
            property: "hasArt"
            value: content.artRequested
        }
        implicitWidth: artSpan + (root.compact ? 0 : textWidth)
        implicitHeight: art.height
        TextMetrics {
            id: titleMetrics
            font: titleLabel.font
            text: root.title
        }
        TextMetrics {
            id: artistMetrics
            font: titleLabel.font
            text: " · " + root.artist
        }
        Item {
            id: art
            width: root.preserveArtwork ? Math.round(height * Math.max(0.5, Math.min(3, root.artworkAspectRatio))) : height
            height: Style.barNowPlayingArt
            visible: content.artReady
            Image {
                id: artwork
                objectName: "nowPlayingBarArt"
                anchors.fill: parent
                source: root.player ? root.player.trackArtUrl : ""
                fillMode: root.preserveArtwork ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                // Size to the widest slot so a new aspect ratio doesn't trigger another decode.
                sourceSize: Qt.size(Math.ceil(Style.barNowPlayingArt * (root.preserveArtwork ? 3 : 1) * root.artworkDecodeScale),
                                    Math.ceil(Style.barNowPlayingArt * root.artworkDecodeScale))
                onStatusChanged: {
                    if (status === Image.Ready && implicitHeight > 0)
                        root.artworkAspectRatio = implicitWidth / implicitHeight;
                }
                asynchronous: true
                smooth: true
            }
        }
        Row {
            x: content.artSpan
            anchors.verticalCenter: art.verticalCenter
            visible: !root.compact
            Text {
                id: titleLabel
                font.family: Shared.PopupStyle.fontFamily
                width: content.titleWidth
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.title
                font.pixelSize: Style.primarySize - 1
                color: root.foregroundColor
            }
            Text {
                visible: content.showArtist
                textFormat: Text.PlainText
                text: " · " + root.artist
                font: titleLabel.font
                color: root.secondaryColor
            }
        }
    }
    readonly property color secondaryColor: Qt.rgba(foregroundColor.r, foregroundColor.g, foregroundColor.b, 0.66)
    menuComponent: NowPlayingMenu {
        adwaita: root.adwaita
        animationsEnabled: root.animationsEnabled
        media: root.media
        preserveArtwork: root.preserveArtwork
    }
}
