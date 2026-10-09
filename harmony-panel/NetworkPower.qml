import QtQuick
import "components"

PopupSwitch {
    id: root
    property alias powered: root.value
    property string interfaceName: ""
    Accessible.name: interfaceName ? qsTr("Wi-Fi power for %1").arg(interfaceName) : qsTr("Wi-Fi power")
}
