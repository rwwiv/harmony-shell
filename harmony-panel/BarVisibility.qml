import QtQuick
import Quickshell.Io

QtObject {
    id: root
    required property var coordinator
    required property var moduleOrder
    property bool shown: true
    property IpcHandler ipc: IpcHandler {
        target: "bar"
        function toggle(): void {
            if (root.shown)
                hide();
            else
                show();
        }
        function show(): void {
            root.shown = true;
        }
        function hide(): void {
            // Clear ownership (and its focus grab) before unmapping any bar.
            root.coordinator.dismiss();
            root.shown = false;
        }
        function visible(): bool {
            return root.shown;
        }
        function resetOrder(): bool {
            root.coordinator.dismiss();
            return root.moduleOrder.commit(root.moduleOrder.defaults);
        }
    }
}
