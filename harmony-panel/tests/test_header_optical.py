"""Native-scale header ink and stable geometry, with no desktop services."""

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from PIL import Image

PANEL = Path(__file__).resolve().parents[1]
# Production header sizes and title strings. Each family's states share one origin.
FAMILIES = {
    "battery": (
        "100%",
        26,
        "BatteryIcon { implicitWidth: 26; implicitHeight: 18; available: true; percentage: 100; STATE }",
        ["holding: true", "charging: true", "", "available: false"],
    ),
    "speaker": (
        "Volume",
        26,
        "AudioIcon { volume: 1; STATE }",
        ["", "volume: 0.65", "volume: 0.2", "volume: 0", "muted: true"],
    ),
    "microphone": (
        "Microphone",
        26,
        "AudioIcon { microphone: true; STATE }",
        ["", "muted: true"],
    ),
    "network": (
        "Network",
        26,
        "NetworkIcon { networkState: ({STATE}) }",
        [
            'available: true, connected: true, kind: "wifi", signal: 100',
            'available: true, connected: true, kind: "ethernet"',
            'available: true, connected: false, kind: "wifi", signal: 0',
            "available: false",
            'available: true, connected: true, kind: "wifi", signal: 20',
            'available: true, connected: true, kind: "wifi", signal: 50',
        ],
    ),
    "bluetooth": (
        "Bluetooth",
        26,
        "BluetoothIcon { bluetoothState: ({STATE}) }",
        [
            'available: true, power: "on", connected: true',
            'available: true, power: "on", connected: false',
            'available: true, power: "off"',
            'available: true, power: "blocked"',
            "available: false",
        ],
    ),
    "vpn": (
        "Tailscale",
        26,
        "VpnIcon { vpnState: ({STATE}) }",
        ["connected: true", "connected: false", "connected: false, partial: true"],
    ),
    "controls": (
        "Controls",
        40,
        'HarmonySymbolIcon { implicitWidth: 40; implicitHeight: 40; symbol: Icons.IconStyle.heavy ? "dela" : "mochiy" }',
        [""],
    ),
    "dnd": (
        "Do not disturb",
        26,
        "DndIcon { dndEnabled: STATE }",
        ["true", "false", "null"],
    ),
    "idle": (
        "Keep awake",
        26,
        "IdleIcon { inhibited: STATE }",
        ["true", "false", "null", 'false; inactiveStyle: "slashed"'],
    ),
    "session": ("Session", 40, "SessionIcon {}", [""]),
}


def render(directory, heavy=False, narrow=False):
    directory = Path(directory)
    config = directory / "qml"
    config.mkdir()
    for path in PANEL.iterdir():
        if path.name != "shell.qml" and (
            path.suffix in (".qml", ".js") or path.name in ("assets", "components")
        ):
            (config / path.name).symlink_to(path)
    rows = []
    for family, (title, size, icon, states) in FAMILIES.items():
        for index, state in enumerate(states):
            artwork = icon.replace("STATE", state)
            # A state override replaces the default, never duplicates a QML binding.
            if state.startswith("volume:"):
                artwork = artwork.replace("volume: 1; ", "")
            if state == "available: false":
                artwork = artwork.replace("available: true; ", "")
            role = (
                "PopupHeader"
                if family == "session"
                else "PopupTitle"
                if family == "controls"
                else "CompactPopupTitle"
            )
            metrics = (
                f"iconSize: {size}; iconSlotHeight: 48;"
                if family in ("session", "controls")
                else ""
            )
            if family in ("speaker", "microphone"):
                audio_state = state or "volume: 1"
                rows.append(f'''AudioMenu {{ objectName: "{family}:{index}"; width: parent.width;
                    property var header: probe.headerFor(contentItem)
                    height: header ? header.implicitHeight : 0; clip: true; available: true;
                    devices: [{{id: 1, name: "Fixture", selected: true}}];
                    microphone: {str(family == "microphone").lower()}; {audio_state}
                }}''')
                continue
            rows.append(f'''{role} {{ objectName: "{family}:{index}"; width: parent.width;
                title: {json.dumps(title)}; subtitle: "Status"; {metrics}
                iconComponent: {artwork} }}''')
    source = (
        """import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "components"
import "assets/icons" as Icons
Scope {
 id: probe
 property var profileGeometry: []
 function headerFor(item) {
   if (item.objectName === "popupHeader") return item;
   for (const child of item.children) {
     const header = headerFor(child);
     if (header) return header;
   }
   return null;
 }
 function rememberGeometry() {
   profileGeometry.push(canvas.children.map(item => {
    const h = item.header || item;
    return {width: item.width, height: item.height,
     tx: h.titleLabel.mapToItem(canvas, 0, 0).x, ty: h.titleLabel.mapToItem(canvas, 0, 0).y};
   }));
 }
 FloatingWindow {
  implicitWidth: WIDTH; implicitHeight: HEIGHT; color: "black"
  Column { id: canvas; width: parent.width; spacing: 12
   ROWS
  }
 }
 FileView { id: output; path: Quickshell.env("TEST_OUTPUT"); preload: false }
 Timer { interval: 100; running: true; onTriggered: probe.rememberGeometry() }
 Timer { interval: 200; running: true; onTriggered: Icons.IconStyle.heavy = !Icons.IconStyle.heavy }
 Timer { interval: 350; running: true; onTriggered: probe.rememberGeometry() }
 Timer { interval: 450; running: true; onTriggered: Icons.IconStyle.heavy = !Icons.IconStyle.heavy }
 Timer { interval: 600; running: true; onTriggered: {
  probe.rememberGeometry();
   const rows = canvas.children.map(item => {
    const h = item.header || item;
   const p = h.loadedIcon.mapToItem(canvas, 0, 0);
   const t = h.titleLabel.mapToItem(canvas, 0, 0);
    return {name: item.objectName, y: item.y, height: h.height, x: p.x, iy: p.y,
    scale: h.loadedIcon.parent.scale, iw: h.loadedIcon.width, ih: h.loadedIcon.height,
    tx: t.x, ty: t.y, th: h.titleLabel.height, tw: h.titleLabel.width,
     opticalGap: h.iconOpticalGap,
     opticalLeft: h.loadedIcon.mapToItem(canvas, h.iconOpticalBounds.x, 0).x,
    opticalRight: h.loadedIcon.mapToItem(canvas, h.iconOpticalBounds.x + h.iconOpticalBounds.width, 0).x};
  });
  canvas.grabToImage(image => {
   if (!image.saveToFile(Quickshell.env("TEST_IMAGE"))) throw new Error("capture failed");
   output.setText(JSON.stringify({rows: rows, profileGeometry: probe.profileGeometry})); Qt.quit();
  });
 } }
 Component.onCompleted: Icons.IconStyle.heavy = HEAVY
}""".replace("WIDTH", "150" if narrow else "328")
        .replace("HEIGHT", str(len(rows) * 100))
        .replace("ROWS", "\n".join(rows))
        .replace("HEAVY", str(heavy).lower())
    )
    (config / "shell.qml").write_text(source)
    runtime = directory / "runtime"
    runtime.mkdir(mode=0o700)
    env = {
        key: value
        for key, value in os.environ.items()
        if not key.startswith("HARMONY_")
        and key not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")
    } | {
        "QT_QPA_PLATFORM": "offscreen",
        "QT_QUICK_BACKEND": "rhi",
        "QSG_RHI_BACKEND": "opengl",
        "PYTHONDONTWRITEBYTECODE": "1",
        "QT_SCALE_FACTOR": "1",
        "XDG_RUNTIME_DIR": str(runtime),
        "XDG_CACHE_HOME": str(directory / "cache"),
        "XDG_STATE_HOME": str(directory / "state"),
        "TEST_OUTPUT": str(directory / "result.json"),
        "TEST_IMAGE": str(directory / "headers.png"),
    }
    result = subprocess.run(
        ["quickshell", "--path", str(config)],
        env=env,
        capture_output=True,
        text=True,
        timeout=20,
        check=False,
    )
    diagnostics = "\n".join(
        line
        for line in (result.stdout + result.stderr).splitlines()
        if "This plugin does not support setting window masks" not in line
    )
    if (
        result.returncode
        or not (directory / "result.json").exists()
        or "WARN" in diagnostics
        or "ERROR" in diagnostics
    ):
        raise AssertionError(result.stdout + result.stderr)
    image = Image.open(directory / "headers.png").convert("RGB")
    data = json.loads((directory / "result.json").read_text())
    if data["profileGeometry"][0] != data["profileGeometry"][2]:
        raise AssertionError("Profile roundtrip did not restore title or host geometry")
    if any(
        before["width"] != other["width"]
        for before, other in zip(
            data["profileGeometry"][0], data["profileGeometry"][1], strict=True
        )
    ):
        raise AssertionError("Profile toggle resized host width")
    geometry = data["rows"]
    for row in geometry:

        def bounds(box):
            return (
                image.crop(box).point(lambda value: 255 if value > 100 else 0).getbbox()
            )

        y, tx = round(row["y"]), round(row["tx"])
        box = (0, y, tx, round(row["y"] + row["height"]))
        row["ink"] = (
            bounds(box)
            or image.crop(box).point(lambda value: 255 if value > 32 else 0).getbbox()
        )
        expanded = bounds((0, max(0, y - 6), tx, round(row["y"] + row["height"]) + 6))
        if expanded:
            row["paintTop"] = expanded[1] - min(6, y)
            row["paintBottom"] = expanded[3] - min(6, y)
        else:
            row["paintTop"], row["paintBottom"] = row["ink"][1], row["ink"][3]
        title = bounds(
            (tx, round(row["ty"]), image.width, round(row["ty"] + row["th"]))
        )
        row["gap"] = tx + title[0] - row["ink"][2]
    return geometry, image.copy()


class HeaderOpticalTests(unittest.TestCase):
    def test_profiles_states_and_narrow_titles(self):
        for heavy in (False, True):
            for narrow in (False, True):
                with (
                    self.subTest(heavy=heavy, narrow=narrow),
                    tempfile.TemporaryDirectory(
                        prefix="header-optical-", dir="/tmp/opencode"
                    ) as temporary,
                ):
                    rows, _ = render(temporary, heavy, narrow)
                    for family in FAMILIES:
                        states = [
                            row for row in rows if row["name"].startswith(family + ":")
                        ]
                        self.assertEqual(len({row["x"] for row in states}), 1, family)
                        self.assertEqual(len({row["tx"] for row in states}), 1, family)
                        if family == "microphone":
                            self.assertEqual(
                                states[0]["x"], 0.8125 if heavy else -2.234375
                            )
                            self.assertEqual(states[0]["ink"][0], 4 if heavy else 3)
                            bearing = int(heavy and narrow)
                            self.assertEqual(states[0]["gap"], 8 - bearing)
                            self.assertEqual(states[1]["gap"], 5 - bearing)
                            self.assertEqual(len({row["height"] for row in states}), 1)
                            self.assertEqual(len({row["tw"] for row in states}), 1)
                            self.assertEqual(
                                len({row["iy"] - row["y"] for row in states}), 1
                            )
                        self.assertLessEqual(
                            abs(
                                min(row["gap"] for row in states)
                                - states[0]["opticalGap"]
                            ),
                            1,
                            family,
                        )
                        for row in states:
                            self.assertEqual(
                                row["opticalGap"],
                                13 if family in ("controls", "session") else 4,
                            )
                            self.assertAlmostEqual(
                                max(row["iw"], row["ih"]) * row["scale"],
                                40 if family in ("controls", "session") else 26,
                                delta=0.001,
                            )
                            self.assertAlmostEqual(
                                row["tx"],
                                row["opticalRight"] + row["opticalGap"],
                                delta=0.001,
                            )
                            self.assertGreaterEqual(row["ink"][0], 0)
                            self.assertAlmostEqual(row["opticalLeft"], 0, delta=0.001)
                            self.assertLessEqual(
                                row["opticalRight"],
                                row["tx"] - row["opticalGap"] + 0.001,
                            )
                            self.assertLessEqual(row["ink"][3], row["height"])
                            self.assertGreaterEqual(row["paintTop"], 0)
                            self.assertLessEqual(row["paintBottom"], row["height"])
                            self.assertGreaterEqual(
                                row["gap"],
                                row["opticalGap"] - 1,
                            )
                            self.assertGreater(row["tw"], 0)


if __name__ == "__main__":
    unittest.main()
