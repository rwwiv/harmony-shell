#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B tests/qmllint.py -W 0 -I /usr/lib/qt6/qml -i components/qmldir NetworkMenu.qml NetworkSection.qml NetworkPower.qml NetworkAction.qml NetworkActions.qml NetworkConnection.qml NetworkChoice.qml tests/NetworkPanelFixture.qml tests/NetworkPanelPreview.qml tests/NetworkSectionsPreview.qml tests/tst_NetworkPanel.qml tests/tst_EmptyStates.qml tests/tst_MenuLayout.qml tests/tst_PopupInteractions.qml tests/tst_Wireless.qml
python3 -B tests/qmllint.py -W 0 -I /usr/lib/qt6/qml -i components/qmldir components/PropertyRow.qml components/PopupCommand.qml components/PopupSection.qml components/PopupSwitch.qml components/PopupChoice.qml components/PopupTitle.qml components/PopupHeader.qml components/PopupListRow.qml components/PopupCredentialPrompt.qml
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_NetworkPanel.qml
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_EmptyStates.qml
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input components/tests/tst_PopupListRow.qml
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input components/tests/tst_PopupCredentialPrompt.qml
