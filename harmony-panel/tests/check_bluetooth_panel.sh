#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
files=(BluetoothMenu.qml WirelessControls.qml WirelessEntry.qml tests/BluetoothPanelFixture.qml tests/BluetoothPanelPreview.qml tests/tst_BluetoothPanel.qml)
for file in "${files[@]}"; do
    /usr/lib/qt6/bin/qmlformat "$file" | diff -u "$file" -
done
python3 -B tests/qmllint.py -W 0 -I /usr/lib/qt6/qml -i components/qmldir "${files[@]}"
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_BluetoothPanel.qml
