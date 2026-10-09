import Quickshell.Io

IpcHandler {
    required property var controller
    target: "dictation"
    function start(): bool {
        return controller.record("start");
    }
    function stop(): bool {
        return controller.record("stop");
    }
    function toggle(): bool {
        return controller.record("toggle");
    }
    function available(): bool {
        return controller.available;
    }
    function settingsAvailable(): bool {
        return controller.settingsAvailable;
    }
}
