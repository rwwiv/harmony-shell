pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../components/auth" as Auth
import "../../components/auth/DisplayScale.js" as DisplayScale
import "../../lock" as Lock

Scope {
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
    LockController {
        id: preview
    }
    FloatingWindow {
        id: window

        readonly property var output: screen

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
            sizeScale: DisplayScale.resolve({
                mode: "physical",
                referenceDpi: 144,
                factor: 1,
                outputs: []
            }, window.output?.name || "", window.output?.physicalPixelDensity || 0, window.output?.devicePixelRatio || 1, window.devicePixelRatio).factor
        }
        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            Rectangle {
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
                        style: appearance
                        text: "Wallpaper"

                        onClicked: presentation.wallpaperEnabled = !presentation.wallpaperEnabled
                    }
                    Auth.AuthButton {
                        selected: presentation.wallpaperDitherStrength > 0
                        style: appearance
                        text: "Dither"

                        onClicked: presentation.wallpaperDitherStrength = selected ? 0 : 1.25
                    }
                    Auth.AuthButton {
                        selected: appearance.motionEnabled
                        style: appearance
                        text: "Motion"

                        onClicked: appearance.motionEnabled = !appearance.motionEnabled
                    }
                }
            }
            Text {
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

                Layout.fillHeight: true
                Layout.fillWidth: true
                controller: preview
                clockDate: clock.date
                style: appearance
            }
        }
    }
}
