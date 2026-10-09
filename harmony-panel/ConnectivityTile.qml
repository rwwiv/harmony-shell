pragma ComponentBehavior: Bound
import QtQuick
import "components/PanelStyle.js" as Style

Item {
    id: root
    property string text: ""
    property var modeEnabled: null
    property bool busy: false
    property bool animationsEnabled: true
    property real cornerRadius: Style.radius
    property bool actionable: true
    property bool checkable: true
    property string description: ""
    property Component iconComponent
    readonly property color foregroundColor: main.foregroundColor
    readonly property alias mainButton: main
    readonly property alias detailsButton: details
    signal toggleRequested
    signal detailsRequested
    implicitHeight: 48
    ControlsTile {
        id: main
        animationsEnabled: root.animationsEnabled
        objectName: "connectivityMain"
        width: parent.width - details.width
        height: parent.height
        text: root.text
        cornerRadius: root.cornerRadius
        joinedRight: true
        horizontalPadding: 4
        iconSize: 20
        iconSpacing: 4
        modeEnabled: root.modeEnabled
        busy: root.busy
        enabled: root.actionable && !root.busy
        iconComponent: root.iconComponent
        Accessible.description: root.description + (root.busy ? ". Changing…" : "")
        Accessible.checkable: root.checkable
        Accessible.checked: root.checkable && inverted
        onClicked: root.toggleRequested()
        Rectangle {
            objectName: "requestProgress"
            visible: root.busy
            height: 2
            width: parent.width - 16
            x: 8
            y: parent.height - 5
            color: main.foregroundColor
        }
    }
    ControlsTile {
        id: details
        animationsEnabled: root.animationsEnabled
        objectName: "connectivityDetails"
        anchors.right: parent.right
        width: 40
        height: parent.height
        horizontalPadding: 0
        cornerRadius: root.cornerRadius
        joinedLeft: true
        modeEnabled: root.modeEnabled
        stateSource: main
        enabled: true
        Accessible.checkable: false
        Accessible.checked: false
        Accessible.name: root.text + " details"
        Accessible.description: "Open " + root.text + " details"
        contentItem: Item {
            UtilityIcon {
                anchors.centerIn: parent
                kind: "down"
                rotation: -90
                color: details.foregroundColor
            }
        }
        onClicked: root.detailsRequested()
    }
    Rectangle {
        x: main.width - 1
        y: 1
        width: 1
        height: parent.height - 2
        color: main.foregroundColor
        opacity: 0.16
    }
}
