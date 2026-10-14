import QtQuick

Item {
    id: root

    property string source: ""
    readonly property rect layoutBounds: Qt.rect(0, 0, 12, 12)
    readonly property bool fallback: image.status !== Image.Ready

    implicitWidth: 12
    implicitHeight: 12

    Image {
        id: image

        anchors.fill: parent
        source: root.source
        sourceSize.width: width
        sourceSize.height: height
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        visible: !root.fallback
    }

    TrayIcon {
        anchors.fill: parent
        visible: root.fallback
    }

}
