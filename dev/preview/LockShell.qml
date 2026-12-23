pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../components" as Components
import "../../components/auth" as Auth
import "../../lock" as Lock

Scope {
    id: root
    readonly property bool screenshotMode: Quickshell.env("HARMONY_LOCK_PREVIEW_SCREENSHOT") === "1"

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
    LockController {
        id: preview
    }
    Components.WallpaperSetting {
        id: wallpaper
    }
    FloatingWindow {
        id: window

        color: "#100e0d"
        implicitHeight: 740
        implicitWidth: 1100
        minimumSize: Qt.size(460, 420)
        title: "Harmony lock · fake-backed preview"
        visible: true

        onClosed: Qt.quit()

        Auth.AuthStyle {
            id: appearance

            overWallpaper: true
        }
        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            Rectangle {
                visible: !root.screenshotMode
                Layout.fillWidth: true
                color: appearance.surface
                implicitHeight: controls.implicitHeight + 16

                Flow {
                    id: controls

                    anchors.left: parent.left
                    anchors.margins: 8
                    anchors.right: parent.right
                    anchors.top: parent.top
                    spacing: 8

                    Auth.AuthButton {
                        style: appearance
                        text: "Starting lock"

                        onClicked: preview.selectScenario("preparing")
                    }
                    Auth.AuthButton {
                        style: appearance
                        text: "Password + fingerprint"

                        onClicked: preview.selectScenario("fingerprint")
                    }
                    Auth.AuthButton {
                        style: appearance
                        text: "Password only"

                        onClicked: preview.selectScenario("password")
                    }
                    Auth.AuthButton {
                        style: appearance
                        text: "Password retry"

                        onClicked: preview.selectScenario("retry")
                    }
                    Auth.AuthButton {
                        style: appearance
                        text: "Backend failure"

                        onClicked: preview.selectScenario("unavailable")
                    }
                    Auth.AuthButton {
                        selected: presentation.wallpaperEnabled
                        Accessible.checkable: true
                        Accessible.checked: selected
                        style: appearance
                        text: "Wallpaper"

                        onClicked: presentation.wallpaperEnabled = !presentation.wallpaperEnabled
                    }
                    Auth.AuthButton {
                        selected: presentation.wallpaperDitherStrength > 0
                        Accessible.checkable: true
                        Accessible.checked: selected
                        style: appearance
                        text: "Dither"

                        onClicked: presentation.wallpaperDitherStrength = selected ? 0 : 1.25
                    }
                    Auth.AuthButton {
                        selected: appearance.motionEnabled
                        Accessible.checkable: true
                        Accessible.checked: selected
                        style: appearance
                        text: "Motion"

                        onClicked: appearance.motionEnabled = !appearance.motionEnabled
                    }
                }
            }
            Text {
                visible: !root.screenshotMode
                Layout.fillWidth: true
                color: appearance.secondary
                font.pixelSize: appearance.quietSize
                horizontalAlignment: Text.AlignHCenter
                text: "Preview only · dummy text only · no session lock or authentication"
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            Lock.Presentation {
                id: presentation

                wallpaperTiming: Quickshell.env("HARMONY_LOCK_WALLPAPER_TIMING") === "1"
                wallpaperSource: wallpaper.image ? wallpaper.fileUrl(wallpaper.image) : ""

                Layout.fillHeight: true
                Layout.fillWidth: true
                controller: preview
                clockDate: clock.date
                style: appearance
            }
        }
    }
}
