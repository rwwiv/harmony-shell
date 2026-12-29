import QtQuick
import Quickshell
import Quickshell.Io
import "components" as Shared
import "components/motion" as Motion
import "harmony-panel" as Panel
import "harmony-panel/RuntimePaths.js" as Paths

ShellRoot {
    id: root
    readonly property string helperDirectory: Paths.helpers(Quickshell.shellPath("harmony-panel"),
        Quickshell.env("HOME"), Quickshell.env("XDG_DATA_HOME"), Quickshell.env("HARMONY_HELPER_ROOT"), Quickshell.env("HARMONY_SHARE_ROOT"))
    readonly property var cacheTarget: wallpaper.initialLookupPending ? null
        : !wallpaper.usePreparedCache ? "" : (wallpaper.proposal?.image || wallpaper.image || null)
    readonly property list<string> helper: ["/usr/bin/timeout", "--kill-after=1s", "15s",
        "/usr/bin/prlimit", "--as=1073741824", "--", helperDirectory + "/wallpaper-cache"]
    property var cacheRequest: null
    property string appliedImage: ""

    onCacheTargetChanged: cacheUpdate.restart()

    Shared.WallpaperSetting {
        id: wallpaper
        rotate: true
    }
    Process {
        running: wallpaper.usePreparedCache && wallpaper.preparedFormats.length === 0
        command: root.helper.concat(["--formats"])
        stdout: StdioCollector {
            id: formats
        }
        onExited: (code, status) => {
            if (code === 0 && status === 0) {
                wallpaper.preparedFormats = formats.text.split("\n").filter(format => /^[a-z0-9]+$/.test(format));
                if (wallpaper.preparedFormats.length > 0)
                    return;
            }
            console.warn("harmony wallpaper cache: could not discover installed raster formats");
        }
    }
    Timer {
        id: cacheUpdate
        interval: 50
        onTriggered: {
            const target = root.cacheTarget;
            if (cacheWriter.running || target === null || target === root.cacheRequest || (target && target === root.appliedImage))
                return;
            root.cacheRequest = target;
            cacheWriter.running = true;
        }
    }
    Process {
        id: cacheWriter
        command: root.helper.concat(root.cacheRequest ? ["--prepare", root.cacheRequest] : ["--clear"])
        stderr: SplitParser {
            onRead: line => console.warn(line)
        }
        onExited: (code, status) => {
            const target = root.cacheRequest;
            const success = code === 0 && status === 0;
            if (success) {
                root.appliedImage = target;
                console.info("harmony wallpaper cache: " + (target ? "updated" : "cleared"));
            }
            else
                console.warn("harmony wallpaper cache: generation failed exit=" + code + " status=" + status);
            if (target && wallpaper.usePreparedCache)
                wallpaper.prepared(target, success);
            if (target !== root.cacheTarget)
                cacheUpdate.restart();
        }
    }
    Timer {
        interval: wallpaper.intervalMinutes * 60000
        running: wallpaper.folder !== "" && wallpaper.intervalMinutes > 0
        repeat: true
        onTriggered: {
            const result = wallpaper.next();
            if (result === "accepted")
                console.info("harmony wallpaper: scheduled shuffle accepted");
            else
                console.warn("harmony wallpaper: scheduled shuffle skipped result=" + result);
        }
    }
    Panel.DesktopWallpaper {
        enabled: true
        imagePath: wallpaper.usePreparedCache ? root.appliedImage : wallpaper.image
        animate: Motion.MotionPreference.animationsEnabled
    }
    IpcHandler {
        target: "wallpaper"
        function next(): string {
            return wallpaper.next();
        }
    }
}
