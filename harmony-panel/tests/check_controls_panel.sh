#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B tests/qmllint.py -W 0 -I /usr/lib/qt6/qml ControlsButton.qml ControlsIcon.qml HarmonySymbolIcon.qml ControlsMenu.qml LegacyControlsMenu.qml ControlsTile.qml ConnectivityTile.qml PanelInstance.qml TrayCell.qml TrayStrip.qml TrayTile.qml TrayStation.qml TrayWell.qml tests/HarmonySymbolPreview.qml tests/ControlsPanelPreview.qml tests/tst_ControlsPanel.qml tests/tst_Controls.qml tests/tst_Connectivity.qml tests/tst_ControlsStudy.qml
for test in ControlsPanel Controls ControlsStudy Connectivity; do
    env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input "tests/tst_${test}.qml"
done
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_TrayGrid.qml TrayGrid::test_geometry_order_passive_duplicates_and_empty TrayGrid::test_closing_root_reset_scrolling_and_details_release_menu TrayGrid::test_menu_keyboard_tree_dismissal_restores_focus_and_mask
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_StateMotion.qml StateMotion::test_visual_state_fades_while_semantic_state_changes_immediately:tile
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_MotionCoverage.qml MotionCoverage::test_toggle_disable_and_unknown_finish_in_flight_state_and_pointer
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_PanelStyle.qml PanelStyle::test_live_palette_updates_existing_button_states PanelStyle::test_exact_session_palette PanelStyle::test_inverse_tile_and_quiet_disclosures
env -u WAYLAND_DISPLAY python3 -B -m unittest discover -s tests -p test_bar_spacing.py -v
