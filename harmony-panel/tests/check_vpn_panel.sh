#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B tests/qmllint.py -W 0 -I /usr/lib/qt6/qml VpnMenu.qml tests/VpnPanelFixture.qml tests/VpnPanelPreview.qml tests/tst_VpnPanel.qml tests/tst_Vpn.qml
for test in tests/tst_VpnPanel.qml tests/tst_Vpn.qml; do
    env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input "$test"
done
