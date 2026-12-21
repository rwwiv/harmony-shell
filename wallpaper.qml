import QtQuick
import Quickshell
import Quickshell.Io
import "components" as Shared
import "components/motion" as Motion
import "harmony-panel" as Panel

ShellRoot {
    Shared.WallpaperSetting {
        id: wallpaper
        rotate: true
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
        imagePath: wallpaper.image
        animate: Motion.MotionPreference.animationsEnabled
    }
    IpcHandler {
        target: "wallpaper"
        function next(): string {
            return wallpaper.next();
        }
    }
}
