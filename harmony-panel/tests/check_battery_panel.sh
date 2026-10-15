#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B tests/qmllint.py -W 0 -I /usr/lib/qt6/qml BatteryMenu.qml BatteryPresentation.js tests/BatteryPanelPreview.qml tests/tst_BatteryMenu.qml tests/tst_MenuLayout.qml tests/tst_PopupInteractions.qml
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_BatteryMenu.qml
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_MenuLayout.qml MenuLayout::test_battery_paragraph_and_action_metrics MenuLayout::test_battery_details_preserve_observations_and_reset MenuLayout::test_hover_text_geometry:battery MenuLayout::test_frame_padding_and_scroll_endpoints:battery MenuLayout::test_profiles_fit_with_selection_and_error
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_PopupInteractions.qml PopupInteractions::test_headers_and_mute_states:battery
