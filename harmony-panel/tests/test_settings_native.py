"""Real FileView updates against hidden panel hosts; no production settings writes."""

import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

SOURCE = """
import QtQuick
import Quickshell
import Quickshell.Io
import "." as Panel
import "components" as Shared
import "assets/icons" as Icons
Scope {
    id: root
    property string identity: String(Date.now()) + Math.random()
    property int ticks: 0
    property var originals: []
    property var originalSettings: settings
    property var originalService: service
    property var originalCoordinator: coordinator
    Panel.PanelSettings { id: settings }
    Binding { target: Shared.PopupStyle; property: "palette"; value: settings.snapshot.appearance.popup }
    Binding { target: Shared.PopupStyle; property: "roundedCorners"; value: settings.snapshot.appearance.roundedCorners }
    Binding { target: Icons.IconStyle; property: "heavy"; value: settings.snapshot.appearance.heavy }
    Shared.PopupCommand { id: command; visible: false }
    Panel.OsdView { id: osd; visible: false }
    property int symbolActions: 0
    Panel.ControlsButton {
        id: symbolButton
        visible: false
        centerPitch: 38
        onPopupRequested: root.symbolActions++
        onDndToggleRequested: root.symbolActions++
        onIdleToggleRequested: root.symbolActions++
    }
    Loader { id: symbolMenu; visible: false; sourceComponent: symbolButton.menuComponent }
    Panel.TrayModuleButton {
        id: trayButton
        visible: false
        centerPitch: 38
        trayGlyph: settings.snapshot.appearance.trayGlyph
    }
    function named(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children || []) {
            const result = named(child, name);
            if (result) return result;
        }
        return null;
    }
    property var originalSymbolButton: symbolButton
    property var originalSymbolMenu: null
    Shared.PopupSurface { id: surface; width: 200; height: 200; visible: false }
    Shared.PopupListSurface { id: list; visible: false; contentItem: Item { implicitHeight: 40 } }
    Shared.PopupActionRow { id: button; visible: false }
    Panel.SessionActionRow { id: session; visible: false }
    Panel.SessionActionRow { id: opaqueSession; fillOpacity: 1; visible: false }
    property var originalControls: [surface, list, button, session, opaqueSession, command, osd]
    QtObject {
        id: service
        readonly property var settings: root.originalSettings
        readonly property var clock: clock
        readonly property var monitors: Quickshell.screens.map((screen, i) => ({
            name: screen.name, id: i, activeWorkspace: {id: i + 1}
        }))
        readonly property var workspaces: monitors.map(monitor => ({
            id: monitor.id + 1, name: String(monitor.id + 1), monitor: monitor,
            toplevels: {values: [{}]}, urgent: false
        }))
    }
    QtObject { id: clock; property date date: new Date(2026, 8, 29, 12, 0) }
    Panel.PopupCoordinator { id: coordinator }
    Component { id: empty; Item { width: 100; height: 28 } }
    // Exercise shared injection into multiple hosts even on a single-monitor desktop.
    Panel.PanelInstance {
        services: service
        coordinator: root.originalCoordinator
        screen: Quickshell.screens[0]
        presentationVisible: false
        contentComponent: empty
    }
    Variants {
        model: Quickshell.screens
        delegate: Panel.PanelInstance {
            required property var modelData
            services: service
            coordinator: root.originalCoordinator
            screen: modelData
            presentationVisible: false
            contentComponent: empty
        }
    }
    FileView { id: output; path: Quickshell.env("TEST_OUTPUT"); preload: false }
    Timer {
        interval: 40
        running: true
        repeat: true
        onTriggered: {
            const hosts = coordinator.hosts;
            if (!hosts.length) return;
            const rows = hosts.map(host => {
                const loader = host.bar.contentItem.children.find(c => c.objectName === "panelLeftContent");
                const right = host.bar.contentItem.children.find(c => c.objectName === "panelRightContent");
                const clock = host.bar.contentItem.children.find(c => c.objectName === "panelClock");
                return {host: host, bar: host.bar, popup: host.popup, strip: loader.item,
                    loader: loader, right: right, clock: clock};
            });
            if (!root.originals.length) {
                root.originals = rows;
                root.originalSymbolMenu = symbolMenu.item;
            }
            output.setText(JSON.stringify({
                identity: root.identity, ticks: ++root.ticks,
                snapshot: settings.snapshot, error: settings.errorText,
                trayGlyph: trayButton.trayGlyph,
                corners: {command: command.background.radius, osd: osd.radius},
                osdHeight: osd.height,
                symbols: {bar: named(symbolButton, "harmonySymbolIcon").symbol,
                    header: named(symbolMenu.item, "harmonySymbolIcon").symbol,
                    width: symbolButton.width, height: symbolButton.height, actions: root.symbolActions},
                colors: {
                    surface: String(surface.color), edge: String(surface.border.color),
                    shadow: String(surface.children.find(c => c.objectName === "popupShadow").color),
                    list: String(list.background.color), button: String(button.background.color),
                    session: String(session.background.color), opaqueSession: String(opaqueSession.background.color)
                },
                stable: root.originalSettings === settings && root.originalService === service
                    && root.originalSymbolButton === symbolButton && root.originalSymbolMenu === symbolMenu.item
                    && root.originalControls.every((c, i) => c === [surface, list, button, session, opaqueSession, command, osd][i])
                    && root.originalCoordinator === coordinator && rows.length === root.originals.length
                    && rows.every((r, i) => r.host === root.originals[i].host
                        && r.bar === root.originals[i].bar && r.popup === root.originals[i].popup
                        && r.strip === root.originals[i].strip),
                screens: rows.map(r => ({mode: r.strip.animationMode,
                    effective: r.strip.effectiveAnimationMode, duration: r.strip.animationDuration,
                    inset: r.loader.x, rightInset: r.bar.width - r.right.x - r.right.width,
                    fullWidth: r.bar.width === r.host.screen.width
                        && r.bar.mask.item.width === r.host.screen.width && r.bar.mask.item.x === 0,
                    centered: r.clock.x + r.clock.width / 2 === r.bar.width / 2,
                    study: r.host.desktopStudyEnabled,
                    hidden: !r.bar.visible && !r.popup.visible}))
            }));
        }
    }
}
"""


class SettingsNativeTests(unittest.TestCase):
    def test_settings_update_atomically_without_recreating_panel(self):
        display = os.environ.get("WAYLAND_DISPLAY")
        runtime = os.environ.get("XDG_RUNTIME_DIR")
        if not display or not runtime:
            self.skipTest("Requires an existing Wayland connection")
        with tempfile.TemporaryDirectory(prefix="s", dir="/tmp/opencode") as directory:
            root = Path(directory)
            config = root / "qml"
            config.mkdir()
            panel = Path(__file__).parents[1]
            for path in panel.iterdir():
                if path.name != "shell.qml" and (
                    path.suffix in (".qml", ".js") or path.name in ("components", "assets")
                ):
                    # Isolate the watcher test from concurrent source edits and
                    # formatter saves; only the external settings file changes.
                    if path.is_dir():
                        shutil.copytree(path, config / path.name, ignore=shutil.ignore_patterns("tests", "__pycache__"))
                    else:
                        shutil.copy2(path, config / path.name)
            (config / "shell.qml").write_text(SOURCE)
            (root / "hypr").symlink_to(Path(runtime) / "hypr")
            settings = root / "config/harmony-panel/settings.json"
            settings.parent.mkdir(parents=True)
            output = root / "result.json"
            with (root / "process.log").open("w+") as log:
                process = subprocess.Popen(
                    ["quickshell", "--path", str(config)],
                    env=os.environ
                    | {
                        "WAYLAND_DISPLAY": str(Path(runtime) / display),
                        "XDG_RUNTIME_DIR": str(root),
                        "XDG_CONFIG_HOME": str(root / "config"),
                        "XDG_CACHE_HOME": str(root / "cache"),
                        "XDG_STATE_HOME": str(root / "state"),
                        "TEST_OUTPUT": str(output),
                        "QT_QPA_PLATFORM": "wayland",
                        "QT_QUICK_BACKEND": "software",
                        "HARMONY_NATIVE_WIRELESS_CONTROLS": "1",
                        "HARMONY_PANEL_PRIMARY": "0",
                        "HARMONY_CALENDAR_EVENTS": "1",
                        "HARMONY_RESIZE_PROBE_HIDDEN": "0",
                    },
                    stdout=log,
                    stderr=subprocess.STDOUT,
                )
                identity = None
                previous_tick = 0
                checks = 0
                default_appearance = None

                def expect(snapshot, error="", effective=None, popup=None, rounded=True, symbol="mochiy", dictation=False, study=True, launcher=False, tray_backing="tile", tray_glyph="layers", captive_portal=False):
                    nonlocal identity, previous_tick, checks, default_appearance
                    expected = {
                        "dictation": {"enabled": dictation},
                        "network": {"captivePortalCheck": captive_portal},
                        "panel": {"edgeInset": snapshot["edgeInset"], "studyLayout": study, "launcherButton": launcher},
                        "workspaces": {
                            key: snapshot[key] for key in ("animation", "durationMs")
                        },
                    }
                    deadline = time.monotonic() + 6
                    result = {}
                    while time.monotonic() < deadline:
                        try:
                            result = json.loads(output.read_text())
                            if default_appearance is None:
                                default_appearance = result["snapshot"]["appearance"]
                            expected["appearance"] = {"popup": popup or default_appearance["popup"], "roundedCorners": rounded, "heavy": symbol == "dela", "trayBacking": tray_backing, "trayGlyph": tray_glyph}
                        except (FileNotFoundError, json.JSONDecodeError):
                            pass
                        if (
                            result.get("ticks", 0) > previous_tick + 2
                            and result.get("snapshot") == expected
                            and (
                                error in result.get("error", "")
                                if error
                                else not result.get("error")
                            )
                        ):
                            break
                        if process.poll() is not None:
                            break
                        time.sleep(0.04)
                    log.flush()
                    log.seek(0)
                    logs = log.read()
                    self.assertIsNone(process.poll(), logs)
                    self.assertEqual(result.get("snapshot"), expected, logs)
                    self.assertGreater(result.get("ticks", 0), previous_tick + 2, logs)
                    if error:
                        self.assertIn(error, result["error"], logs)
                    else:
                        self.assertEqual(result["error"], "", logs)
                    if identity is None:
                        identity = result["identity"]
                    self.assertEqual(result["identity"], identity, logs)
                    self.assertTrue(result["stable"], logs)
                    self.assertEqual(result["trayGlyph"], tray_glyph, logs)
                    self.assertEqual(result["symbols"], {"bar": symbol, "header": symbol, "width": 38, "height": 28, "actions": 0}, logs)
                    self.assertEqual(result["corners"], {"command": 4 if rounded else 0, "osd": result["osdHeight"] / 2}, logs)
                    palette = expected["appearance"]["popup"]

                    def color(group, key="color", opacity=None):
                        fill = palette[group]
                        alpha = round(255 * (fill["opacity"] if opacity is None else opacity))
                        return ("#" + f"{alpha:02x}" + fill[key][1:]).lower() if alpha != 255 else fill[key].lower()

                    self.assertEqual(result["colors"], {
                        "surface": color("surface"), "edge": color("edge"), "shadow": color("shadow"),
                        "list": color("list"), "button": color("button", "normal"),
                        "session": color("button", "normal", 1),
                        "opaqueSession": color("button", "normal", 1),
                    }, logs)
                    self.assertGreaterEqual(len(result["screens"]), 2)
                    for screen in result["screens"]:
                        self.assertEqual(
                            screen,
                            {
                                "mode": snapshot["animation"],
                                "effective": effective or snapshot["animation"],
                                "duration": snapshot["durationMs"],
                                # Current bar reserves 4px status dots plus its
                                # optical gaps; settings change the base inset.
                                "inset": snapshot["edgeInset"] + 4,
                                "rightInset": max(8, snapshot["edgeInset"] - 4,
                                                  max(12, (snapshot["edgeInset"] - 4) / 2) + 1),
                                "fullWidth": True,
                                "centered": True,
                                "study": study,
                                "hidden": True,
                            },
                            logs,
                        )
                    previous_tick = result["ticks"]
                    checks += 1

                defaults = {"animation": "fade", "durationMs": 80, "edgeInset": 12}
                changed = {"animation": "slide", "durationMs": 200, "edgeInset": 24}
                try:
                    expect(defaults, "read failed")
                    settings.write_text('{"workspaces":')
                    expect(defaults, "invalid JSON")
                    settings.write_text(
                        json.dumps(
                            {
                                "panel": {"edgeInset": 24},
                                "workspaces": {"animation": "slide", "durationMs": 200},
                            }
                        )
                    )
                    expect(changed)
                    for document, error in [
                        (
                            '{"workspaces": {"animation": "none", "durationMs": "80"}}',
                            "durationMs",
                        ),
                        ('{"workspaces": {"durationMs": -1}}', "durationMs"),
                        ('{"workspaces": {"durationMs": 1001}}', "durationMs"),
                        ('{"workspaces": {"durationMs": 0.5}}', "durationMs"),
                        ('{"workspaces": {"durationMs": true}}', "durationMs"),
                        ('{"workspaces": {"durationMs": 1e999}}', "invalid JSON"),
                        (
                            '{"workspaces": {"leftInset": 12}}',
                            "$.workspaces: unknown key",
                        ),
                        ('{"panel": {"edgeInset": 257}}', "edgeInset"),
                        ('{"panel": {"edgeInset": -1}}', "edgeInset"),
                        ('{"panel": {"edgeInset": 0.5}}', "edgeInset"),
                        ('{"panel": {"edgeInset": true}}', "edgeInset"),
                        ('{"panel": {"edgeInset": "12"}}', "edgeInset"),
                        ('{"panel": {"edgeInset": null}}', "edgeInset"),
                        ('{"panel": {"unknown_SECRET": 12}}', "unknown key"),
                        ('{"panel": null}', "expected object"),
                        (
                            '{"panel":{"edgeInset":12},"workspaces":{"leftInset":24,"animation":"none"}}',
                            "$.workspaces: unknown key",
                        ),
                        (
                            '{"panel":{},"workspaces":{"leftInset":24}}',
                            "$.workspaces: unknown key",
                        ),
                        ('{"workspaces": {"animation": "invalid"}}', "animation"),
                        ('{"workspaces": {"unknown_SECRET": true}}', "unknown key"),
                        ('{"__proto__": {"animation": "none"}}', "unknown key"),
                        ('{"workspaces": null}', "expected object"),
                        ("[]", "expected object"),
                        ("SECRET_MALFORMED", "invalid JSON"),
                    ]:
                        settings.write_text(document)
                        expect(changed, error)
                    replacement = settings.with_suffix(".new")
                    replacement.write_text('{"workspaces":{"animation":"none"}}')
                    replacement.replace(settings)
                    expect(defaults | {"animation": "none"})
                    settings.write_text('{"workspaces":{"durationMs":0}}')
                    expect(defaults | {"durationMs": 0}, effective="none")
                    settings.unlink()
                    expect(
                        defaults | {"durationMs": 0}, "read failed", effective="none"
                    )
                    replacement.write_text(
                        '{"panel":{"edgeInset":256},"workspaces":{"durationMs":1000}}'
                    )
                    replacement.replace(settings)
                    expect(defaults | {"durationMs": 1000, "edgeInset": 256})
                    replacement.write_text("{}")
                    replacement.replace(settings)
                    expect(defaults)
                    settings.write_text('{"panel":{"edgeInset":0}}')
                    expect(defaults | {"edgeInset": 0})
                    settings.write_text('{"panel":{"edgeInset":256}}')
                    expect(defaults | {"edgeInset": 256})
                    settings.write_text('{"panel":{}}')
                    expect(defaults)
                    for enabled in (True, False, True):
                        replacement.write_text(json.dumps({"panel": {"launcherButton": enabled}}))
                        replacement.replace(settings)
                        expect(defaults, launcher=enabled)
                    settings.write_text('{"panel":{"launcherButton":"true","edgeInset":42}}')
                    expect(defaults, "$.panel.launcherButton: expected boolean", launcher=True)
                    settings.write_text('{}')
                    expect(defaults)
                    palette = json.loads(json.dumps(default_appearance["popup"]))
                    # Preserve newer default roles, just as Settings.parse merges them.
                    palette["surface"].update({"color": "#102030", "opacity": 0.4})
                    palette["list"].update({"color": "#304050", "opacity": 0.2})
                    palette["button"].update({"normal": "#506070", "hover": "#607080", "focus": "#708090", "pressed": "#8090a0", "disabled": "#405060", "opacity": 0.8})
                    palette["edge"].update({"color": "#abcdef", "opacity": 0.6})
                    palette["shadow"].update({"color": "#123456", "opacity": 0.2})
                    replacement.write_text(json.dumps({"appearance": {"popup": palette}}))
                    replacement.replace(settings)
                    expect(defaults, popup=palette)
                    for invalid, error in [
                        ({"list": {"opacity": 1.01}}, "opacity"),
                        ({"list": {"opacity": -0.1}}, "opacity"),
                        ({"list": {"opacity": True}}, "opacity"),
                        ({"list": {"opacity": "0.5"}}, "opacity"),
                        ({"surface": {"color": "red"}}, "color"),
                        ({"surface": {"color": "#80112233"}}, "color"),
                        ({"button": {"normal": None}}, "normal"),
                        ({"button": {"unknown_SECRET": 1}}, "unknown key"),
                        ({"list": None}, "expected object"),
                        ({"unknown_SECRET": {}}, "unknown key"),
                    ]:
                        settings.write_text(json.dumps({"panel": {"edgeInset": 42}, "appearance": {"popup": invalid}}))
                        expect(defaults, error, popup=palette)
                    settings.write_text('{"appearance":')
                    expect(defaults, "invalid JSON", popup=palette)
                    settings.unlink()
                    expect(defaults, "read failed", popup=palette)
                    replacement.write_text('{"appearance":{"popup":{"list":{"opacity":0}}}}')
                    replacement.replace(settings)
                    partial = json.loads(json.dumps(default_appearance["popup"]))
                    partial["list"]["opacity"] = 0
                    expect(defaults, popup=partial)
                    settings.write_text('{}')
                    expect(defaults)
                    for rounded in (False, True, False):
                        replacement.write_text(json.dumps({"appearance": {"roundedCorners": rounded}}))
                        replacement.replace(settings)
                        expect(defaults, rounded=rounded)
                    for invalid in ("false", 0, 1, None, [], {}):
                        settings.write_text(json.dumps({"panel": {"edgeInset": 42}, "appearance": {"roundedCorners": invalid}}))
                        expect(defaults, "$.appearance.roundedCorners: expected boolean", rounded=False)
                    settings.write_text('{}')
                    expect(defaults)
                    for symbol in ("dela", "mochiy", "dela"):
                        replacement.write_text(json.dumps({"appearance": {"harmonySymbol": symbol}}))
                        replacement.replace(settings)
                        expect(defaults, symbol=symbol)
                    for invalid in ("brush", "Dela", "", 0, True, None, [], {}):
                        settings.write_text(json.dumps({"panel": {"edgeInset": 42}, "appearance": {"harmonySymbol": invalid}}))
                        expect(defaults, "$.appearance.harmonySymbol: expected mochiy or dela", symbol="dela")
                    settings.unlink()
                    expect(defaults, "read failed", symbol="dela")
                    for heavy in (False, True, False, True):
                        replacement.write_text(json.dumps({"appearance": {"heavy": heavy}}))
                        replacement.replace(settings)
                        expect(defaults, symbol="dela" if heavy else "mochiy")
                    for invalid in ("false", 0, 1, None, [], {}):
                        settings.write_text(json.dumps({"panel": {"edgeInset": 42}, "appearance": {"heavy": invalid}}))
                        expect(defaults, "$.appearance.heavy: expected boolean", symbol="dela")
                    replacement.write_text(json.dumps({"appearance": {"heavy": False, "harmonySymbol": "dela"}}))
                    replacement.replace(settings)
                    expect(defaults)
                    replacement.write_text('{}')
                    replacement.replace(settings)
                    expect(defaults)
                    # FileView retains the last valid snapshot on rejected saves.
                    for enabled in (True, False, True):
                        replacement.write_text(json.dumps({"dictation": {"enabled": enabled}}))
                        replacement.replace(settings)
                        expect(defaults, dictation=enabled)
                    for invalid in ("false", 0, 1, None, [], {}):
                        settings.write_text(json.dumps({"panel": {"edgeInset": 42}, "dictation": {"enabled": invalid}}))
                        expect(defaults, "$.dictation.enabled: expected boolean", dictation=True)
                    for invalid in (None, [], False, "true"):
                        settings.write_text(json.dumps({"dictation": invalid}))
                        expect(defaults, "$.dictation: expected object", dictation=True)
                    settings.write_text('{"dictation":{"unknown_SECRET":true}}')
                    expect(defaults, "$.dictation: unknown key", dictation=True)
                    settings.write_text('{"dictation":{}}')
                    expect(defaults)
                    # Every host follows the layout key live; an absent key reads true.
                    # This fixture owns PanelSettings only, never a live PortalProbe.
                    for enabled in (True, False, True):
                        replacement.write_text(json.dumps({"network": {"captivePortalCheck": enabled}}))
                        replacement.replace(settings)
                        expect(defaults, captive_portal=enabled)
                    for invalid in ("false", 0, 1, None, [], {}):
                        settings.write_text(json.dumps({"network": {"captivePortalCheck": invalid}}))
                        expect(defaults, "$.network.captivePortalCheck: expected boolean", captive_portal=True)
                    settings.write_text('{"network":{"unknown_SECRET":true}}')
                    expect(defaults, "$.network: unknown key", captive_portal=True)
                    settings.write_text('{}')
                    expect(defaults)
                    for study in (False, True, False):
                        replacement.write_text(json.dumps({"panel": {"studyLayout": study}}))
                        replacement.replace(settings)
                        expect(defaults, study=study)
                    for invalid in ("yes", "false", 0, 1, None, [], {}):
                        settings.write_text(json.dumps({"panel": {"edgeInset": 42, "studyLayout": invalid}}))
                        expect(defaults, "$.panel.studyLayout: expected boolean", study=False)
                    settings.write_text('{"panel":{"edgeInset":12}}')
                    expect(defaults)
                    settings.write_text('{}')
                    expect(defaults)
                    for backing in ("well", "tile", "well"):
                        replacement.write_text(json.dumps({"appearance": {"trayBacking": backing}}))
                        replacement.replace(settings)
                        expect(defaults, tray_backing=backing)
                    for invalid in ("circle", "Tile", "", 1, None, True, [], {}):
                        settings.write_text(json.dumps({"panel": {"edgeInset": 42}, "appearance": {"trayBacking": invalid}}))
                        expect(defaults, "$.appearance.trayBacking: expected tile or well", tray_backing="well")
                    settings.unlink()
                    expect(defaults, "read failed", tray_backing="well")
                    replacement.write_text('{"appearance":{}}')
                    replacement.replace(settings)
                    expect(defaults)
                    for glyph in ("circle", "layers", "circle"):
                        replacement.write_text(json.dumps({"appearance": {"trayGlyph": glyph}}))
                        replacement.replace(settings)
                        expect(defaults, tray_glyph=glyph)
                    for invalid in ("ring", "Layers", "", 1, None, True, [], {}):
                        settings.write_text(json.dumps({"panel": {"edgeInset": 42}, "appearance": {"trayGlyph": invalid}}))
                        expect(defaults, "$.appearance.trayGlyph: expected layers or circle", tray_glyph="circle")
                    settings.unlink()
                    expect(defaults, "read failed", tray_glyph="circle")
                    replacement.write_text('{}')
                    replacement.replace(settings)
                    expect(defaults)
                    print(
                        f"Live settings: {checks} snapshots, PID {process.pid}, stable identity {identity}"
                    )
                finally:
                    process.terminate()
                    try:
                        process.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait(timeout=3)
                    log.seek(0)
                    logs = log.read()
                    print(logs)
                self.assertNotIn("Reloading configuration", logs)
                self.assertNotIn("ERROR", logs)
                self.assertNotIn("TypeError", logs)
                self.assertNotIn("ReferenceError", logs)
                self.assertNotIn("SECRET", logs)
                self.assertIn("Harmony settings recovered", logs)
