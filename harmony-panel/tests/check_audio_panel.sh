#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B tests/qmllint.py -W 0 -I /usr/lib/qt6/qml -i components/qmldir AudioMenu.qml ApplicationAudio.qml DictationSettings.qml components/PopupSelector.qml components/PopupCommand.qml components/PopupNavigation.qml components/PopupSection.qml components/PopupHeader.qml components/PopupTitle.qml components/PopupListSurface.qml components/VolumeSlider.qml components/PopupStyle.qml components/PopupSwitch.qml tests/AudioPanelPreview.qml tests/DictationPanelPreview.qml tests/ControlShapePreview.qml tests/tst_AudioMenu.qml tests/tst_VolumeSlider.qml tests/tst_Dictation.qml
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_AudioMenu.qml
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_VolumeSlider.qml
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_Dictation.qml
