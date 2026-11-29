import QtQuick
import "components"

PopupSwitch {
    id: root
    size: "compact"
    property alias powered: root.value
    property string interfaceName: ""
    Accessible.name: qsTr("Wi-Fi")
}
