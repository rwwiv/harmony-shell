import QtQuick
import QtTest
import ".."
import "../assets/icons" as Icons

Rectangle {
    id: stage
    width: 480
    height: 120
    color: "black"
    Component {
        id: audio
        AudioIcon {}
    }
    Component {
        id: network
        NetworkIcon {}
    }
    Component {
        id: bluetooth
        BluetoothIcon {}
    }
    Component {
        id: vpn
        VpnIcon {}
    }
    Component {
        id: battery
        BatteryIcon {
            width: 26
            height: 18
        }
    }
    Component {
        id: dnd
        DndIcon {}
    }
    Component {
        id: idle
        IdleIcon {}
    }
    Component {
        id: power
        PowerModeIcon {}
    }
    Component {
        id: button
        AudioButtonView {
            centerPitch: 38
            animationsEnabled: false
        }
    }
    Component {
        id: controls
        ControlsButton {
            centerPitch: 38
            animationsEnabled: false
        }
    }
    Component {
        id: osd
        OsdView {}
    }
    Component {
        id: badgeSample
        Rectangle {
            property string kind: "battery-charging"
            property color ink: "#e0e0e0"
            property real factor: 1
            width: 26 * factor
            height: 18 * factor
            color: "#9b315d"
            HeavyIcon {
                kind: parent.kind
                color: parent.ink
                level: 1
                scale: parent.factor
                transformOrigin: Item.TopLeft
            }
        }
    }

    TestCase {
        name: "HeavyFamily"
        when: windowShown
        function cleanup() {
            Icons.IconStyle.heavy = false;
        }
        function test_observed_states_data() {
            const rows = [];
            function add(tag, component, props, expected) {
                rows.push({
                    tag: tag,
                    component: component,
                    props: props,
                    expected: expected
                });
            }
            for (const profile of ["ripple", "waybar"]) {
                for (const microphone of [false, true]) {
                    for (const muted of [false, true]) {
                        for (const volume of [0, 0.2, 0.5, 1]) {
                            const kind = microphone ? "microphone" : "speaker";
                            add(profile + kind + muted + volume, audio, {
                                profile: profile,
                                microphone: microphone,
                                muted: muted,
                                volume: volume
                            }, muted ? kind + "-muted" : microphone ? kind : "speaker-" + (volume === 0 ? 0 : volume < 0.35 ? 1 : volume < 0.7 ? 2 : 3));
                        }
                    }
                }
                for (const kind of ["ethernet", "other", "wifi"]) {
                    for (const available of [false, true]) {
                        for (const connected of [false, true]) {
                            for (const signal of [null, 0, 33, 34, 66, 67, 100]) {
                                add(profile + kind + available + connected + signal, network, {
                                    iconProfile: profile,
                                    networkState: {
                                        available: available,
                                        connected: connected,
                                        kind: kind,
                                        signal: signal
                                    }
                                }, !available ? "unknown" : kind !== "wifi" ? connected ? "ethernet" : "ethernet-disconnected" : "wifi-" + (!connected ? 0 : signal === null ? 3 : signal < 34 ? 1 : signal < 67 ? 2 : 3));
                            }
                        }
                    }
                }
                for (const state of ["unknown", "off", "blocked", "on"]) {
                    for (const connected of [false, true]) {
                        add(profile + "bt" + state + connected, bluetooth, {
                            iconProfile: profile,
                            bluetoothState: {
                                available: state !== "unknown",
                                power: state,
                                connected: connected
                            }
                        }, state === "unknown" ? "unknown" : state === "off" || state === "blocked" ? "bluetooth-off" : connected ? "bluetooth-connected" : "bluetooth-on");
                    }
                }
                for (const partial of [false, true]) {
                    for (const connected of [false, true]) {
                        add(profile + "vpn" + partial + connected, vpn, {
                            iconProfile: profile,
                            vpnState: {
                                partial: partial,
                                connected: connected
                            }
                        }, connected ? "tailscale-connected" : partial ? "unknown" : "tailscale-off");
                    }
                }
                for (const available of [false, true]) {
                    for (const charging of [false, true]) {
                        for (const holding of [false, true]) {
                            add(profile + "battery" + available + charging + holding, battery, {
                                iconProfile: profile,
                                available: available,
                                charging: charging,
                                holding: holding,
                                percentage: 51.5
                            }, !available ? "battery-unknown" : charging ? "battery-charging" : holding ? "battery-hold" : "battery-level");
                        }
                    }
                }
            }
            for (const enabled of [null, false, true]) {
                add("dnd" + enabled, dnd, {
                    dndEnabled: enabled
                }, enabled === null ? "unknown" : "dnd");
                add("idle" + enabled, idle, {
                    inhibited: enabled
                }, enabled === null ? "unknown" : enabled ? "awake" : "idle");
            }
            for (const mode of ["balanced", "power-saver", "performance"])
                add(mode, power, {
                    mode: mode
                }, mode);
            return rows;
        }
        function test_observed_states(data) {
            const item = createTemporaryObject(data.component, stage, data.props);
            verify(item);
            const original = Qt.size(item.implicitWidth, item.implicitHeight);
            Icons.IconStyle.heavy = true;
            const paint = findChild(item, "heavyIcon");
            verify(paint.visible);
            compare(paint.kind, data.expected);
            compare(Qt.size(item.implicitWidth, item.implicitHeight), original);
            if (data.expected === "balanced")
                compare(paint.contours.length, 0);
            Icons.IconStyle.heavy = false;
            verify(!paint.visible);
            compare(Qt.size(item.implicitWidth, item.implicitHeight), original);
        }
        function test_continuous_battery_level() {
            const item = createTemporaryObject(battery, stage, {
                available: true,
                percentage: 51.5
            });
            Icons.IconStyle.heavy = true;
            const paint = findChild(item, "heavyIcon");
            compare(paint.level, 0.515);
            const first = paint.contours[2].d;
            item.percentage = 51.6;
            verify(paint.contours[2].d !== first);
            item.available = false;
            compare(paint.kind, "battery-unknown");
            verify(!paint.contours.some(p => p.level));
        }
        function test_badge_cutout_rails_and_plug_clearance_data() {
            const rows = [];
            for (const kind of ["battery-charging", "battery-hold"])
                for (const factor of [1, 2, 4])
                    for (const ink of ["#e0e0e0", "#4a4a4a"])
                        rows.push({
                            tag: kind + factor + ink,
                            kind: kind,
                            factor: factor,
                            ink: ink
                        });
            return rows;
        }
        function test_badge_cutout_rails_and_plug_clearance(data) {
            const item = createTemporaryObject(badgeSample, stage, {
                kind: data.kind,
                factor: data.factor,
                ink: data.ink
            });
            waitForRendering(item);
            const image = grabImage(item);
            const f = data.factor;
            const topEnd = data.kind === "battery-hold" ? 19 : 20;
            for (let x = 4 * f; x < topEnd * f; x++)
                for (let y = 3 * f; y < 5 * f; y++)
                    compare(image.pixel(x, y), item.ink);
            // Both states retain the corrected lower rail through x20.
            for (let x = 4 * f; x < 20 * f; x++)
                for (let y = 13 * f; y < 15 * f; y++)
                    compare(image.pixel(x, y), item.ink);
            if (data.kind === "battery-hold") {
                // Full background pixel column separates rail from upper prong.
                for (let x = 19 * f; x < 20 * f; x++)
                    for (let y = 3 * f; y < 7 * f; y++)
                        compare(image.pixel(x, y), item.color);
                for (let x = 20 * f; x < 22 * f; x++)
                    for (let y = 4 * f; y < 7 * f; y++)
                        compare(image.pixel(x, y), item.ink);
            }
            // The retained open cutout and inner level gap reveal real color.
            compare(image.pixel(18 * f, 8 * f), item.color);
            compare(image.pixel(17 * f, 8 * f), item.color);
            compare(image.pixel(7 * f, 8 * f), item.ink);
            // The slot's top/bottom padding remains clear in both contrast modes.
            for (let x = 0; x < image.width; x++) {
                compare(image.pixel(x, 0), item.color);
                compare(image.pixel(x, image.height - 1), item.color);
            }
        }
        function test_osd_mute_track_and_surface_are_independent() {
            const item = createTemporaryObject(osd, stage, {
                animationsEnabled: false,
                snapshot: {
                    kind: "input",
                    muted: true,
                    level: 0.8
                }
            });
            const bounds = Qt.size(item.width, item.height);
            const surface = item.color;
            for (const heavy of [true, false, true]) {
                Icons.IconStyle.heavy = heavy;
                compare(Qt.size(item.width, item.height), bounds);
                compare(item.color, surface);
                fuzzyCompare(item.color.a, 0.75, 0.001);
                compare(findChild(item, "osdFill").width, 0);
                const paint = findChild(findChild(item, "osdAudioIcon"), "heavyIcon");
                compare(paint.visible, heavy);
                compare(paint.kind, "microphone-muted");
            }
        }
        function test_live_roundtrip_geometry_actions_and_pixels() {
            const item = createTemporaryObject(button, stage, {
                x: 30,
                y: 30,
                microphone: true,
                muted: true
            });
            const control = createTemporaryObject(controls, stage, {
                x: 100,
                y: 30
            });
            let actions = 0;
            control.popupRequested.connect(() => actions++);
            control.dndToggleRequested.connect(() => actions++);
            control.idleToggleRequested.connect(() => actions++);
            waitForRendering(item);
            const before = grabImage(stage);
            const backdrop = findChild(item, "muteBackdrop");
            const bounds = Qt.rect(backdrop.x, backdrop.y, backdrop.width, backdrop.height);
            Icons.IconStyle.heavy = true;
            waitForRendering(item);
            compare(item.width, 38);
            compare(item.height, 28);
            compare(control.width, 38);
            compare(control.height, 28);
            compare(Qt.rect(backdrop.x, backdrop.y, backdrop.width, backdrop.height), bounds);
            compare(findChild(control, "harmonySymbolIcon").symbol, "dela");
            compare(findChild(item, "barAudioIcon").transform[0].y, 0);
            const after = grabImage(stage);
            verify(!before.equals(after));
            Icons.IconStyle.heavy = false;
            waitForRendering(item);
            compare(findChild(control, "harmonySymbolIcon").symbol, "mochiy");
            compare(findChild(item, "barAudioIcon").transform[0].y, -0.5);
            verify(before.equals(grabImage(stage)));
            compare(actions, 0);
        }
    }
}
