import QtQuick
import "components"

PopupSwitch {
    id: root
    property alias powered: root.value
    property string interfaceName: ""
    Accessible.name: qsTr("Wi-Fi")
}
