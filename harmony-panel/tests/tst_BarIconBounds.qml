import ".."
import "../Vpn.js" as Vpn
import QtQuick
import QtTest
import "TailscaleFixture.js" as Tailscale

Rectangle {
    id: fixture

    width: 420
    height: 180
    color: "black"

    Component {
        id: controlsAttentionFactory
        ControlsButton {
            x: 40
            y: 10
            centerPitch: 38
            shadowEnabled: false
            animationsEnabled: false
            transformOrigin: Item.TopLeft
        }
    }

    Component {
        id: audio

        AudioIcon {}
    }

    Component {
        id: battery

        BatteryIcon {}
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

        VpnIcon {
            animationsEnabled: false
        }
    }

    Component {
        id: barComponent

        Item {
            id: bar

            property string profile: "waybar"
            property bool on: true
            property real percentage: 1
            property bool charging: false
            property real volume: 1
            property string kind: "wifi"
            property bool available: true
            property string failure: ""
            // Retain legacy-profile coverage for the rollback path.
            property bool legacyConnectivity: true

            width: row.width + 16
            height: 36

            Row {
                id: row

                objectName: "barRow"
                anchors.centerIn: parent
                spacing: 0

                ControlsButton {
                    objectName: "controlsButton"
                    visible: !bar.legacyConnectivity
                }

                VpnButton {
                    visible: bar.legacyConnectivity
                    animationsEnabled: false
                    objectName: "vpnButton"
                    iconProfile: bar.profile
                    snapshot: bar.available ? Tailscale.snapshot(bar.on ? "connected" : "disconnected") : null
                }

                BluetoothButton {
                    visible: bar.legacyConnectivity
                    objectName: "bluetoothButton"
                    iconProfile: bar.profile
                    errorText: bar.failure
                }

                NetworkButton {
                    objectName: "networkButton"
                    iconProfile: bar.profile
                    snapshot: ({
                            "available": bar.available,
                            "connected": bar.on,
                            "kind": bar.kind,
                            "signal": bar.volume * 100
                        })
                }

                AudioButtonView {
                    animationsEnabled: false
                    objectName: "microphoneButton"
                    iconProfile: bar.profile
                    microphone: true
                    muted: !bar.on
                    volume: bar.volume
                    available: bar.available
                    actionError: bar.failure
                }

                AudioButtonView {
                    animationsEnabled: false
                    objectName: "speakerButton"
                    iconProfile: bar.profile
                    muted: !bar.on
                    volume: bar.volume
                    available: bar.available
                    actionError: bar.failure
                }

                BatteryButton {
                    objectName: "batteryButton"
                    iconProfile: bar.profile
                    snapshot: ({
                            "ready": bar.available,
                            "present": true,
                            "percentage": bar.percentage,
                            "state": bar.charging ? "Charging" : "Discharging",
                            "onBattery": !bar.charging
                        })
                }
            }
        }
    }

    TestCase {
        function test_controls_attention_mapped_ink_and_paint_only_data() {
            const rows = [];
            for (const symbol of ["mochiy", "dela"])
                for (const profile of ["ripple", "waybar"])
                    for (const scale of [1, 1.33, 2])
                        rows.push({tag: symbol + "/" + profile + "/" + scale, symbol: symbol, profile: profile, scale: scale});
            return rows;
        }

        function test_controls_attention_mapped_ink_and_paint_only(data) {
            const button = createTemporaryObject(controlsAttentionFactory, fixture, {
                harmonySymbol: data.symbol, iconProfile: data.profile, scale: data.scale
            });
            const badge = findChild(button, "controlsAttention");
            const dot = findChild(button, "attentionDot");
            const mask = findChild(button, "attentionHalo").children[0];
            const glyph = findChild(button, "harmonySymbolIcon");
            const boundsBefore = button.layoutBounds;
            const mappedInk = glyph.mapToItem(button, glyph.inkBounds.x, glyph.inkBounds.y);
            verify(glyph.inkBounds.width <= 23);
            fuzzyCompare(glyph.inkBounds.height, 14, 0.00001);
            compare(badge.inkBox, Qt.rect(4, 6, 23, 14));
            const center = dot.mapToItem(button, 2.5, 2.5);
            compare(center.x, button.layoutBounds.x + 23);
            compare(center.y, button.layoutBounds.y + 2);
            compare(mask.mapToItem(button, 3.1, 3.1), center);
            verify(center.x + 3.1 < button.width, "halo fits unchanged pitch");
            verify(waitForRendering(button));
            const plain = grabImage(fixture);
            button.notificationController = {ready: true, unseen: 5};
            verify(waitForRendering(button));
            const marked = grabImage(fixture);
            const paintCenter = dot.mapToItem(fixture, 2.5, 2.5);
            const inkOrigin = glyph.mapToItem(fixture, glyph.inkBounds.x, glyph.inkBounds.y);
            let changed = 0;
            for (let y = 0; y < marked.height; ++y)
                for (let x = 0; x < marked.width; ++x)
                    if (marked.pixel(x, y) !== plain.pixel(x, y)) {
                        changed++;
                        // The shared helper switches the glyph to a 4x layer,
                        // so its antialiased edges are resampled as well.
                        const inInk = x + 1 >= inkOrigin.x && x < inkOrigin.x + glyph.inkBounds.width * data.scale
                            && y + 1 >= inkOrigin.y && y < inkOrigin.y + glyph.inkBounds.height * data.scale;
                        const inBadge = Math.hypot(x + 0.5 - paintCenter.x, y + 0.5 - paintCenter.y) <= 3.1 * data.scale + 1;
                        verify(inInk || inBadge, "paint stays within the mapped glyph and badge/halo bounds");
                    }
            verify(changed >= 8, "mapped dot paints actual pixels");
            compare(button.layoutBounds, boundsBefore);
            compare(button.width, 38);
            compare(button.height, 28);
            compare(glyph.mapToItem(button, glyph.inkBounds.x, glyph.inkBounds.y), mappedInk);
            button.notificationController = null;
            verify(waitForRendering(button));
            verify(grabImage(fixture).equals(plain), "clearing restores exact glyph paint");
        }

        // Qt 6.11.2, offscreen OpenGL RHI, DPR 1, JetBrainsMono Nerd Font.
        // Ink is red > 32 on black. Entries are on/off heights in physical pixels.
        // Before:             VPN   BT    Wi-Fi Ethernet Mic   Speaker Battery
        // Waybar heights:     15/15 14/14 14/14 13/14    14/14 13/15   14/14
        // Custom heights:     14/14 14/14 14/14 14/14    15/15 14/14   12/12
        // Waybar centers:     -.5   -1    -1    -.5/-1   0     -.5     -1
        // Custom centers:     0     0     +2    0        -.5   0       0
        // After:
        // Waybar:             15/15 14/14 14/14 13/14    14/14 13/15   14/14
        // Custom:             14/14 14/14 14/14 14/14    15/15 14/14   12/12
        // Waybar centers:     +.5   0     0     +.5/0    0     +.5     0
        // Standalone Custom:  0     0     0     0        +.5   0       0
        // Bar-only Custom microphone correction centers ink at 0 (see below).
        // Centers use pixel edges: (top + bottom + 1) / 2 minus root center.
        // These are ink bounds, not proof of equal perceived visual weight.

        function test_grouped_connectivity_preserves_envelope_gap() {
            const bar = createTemporaryObject(barComponent, fixture, {
                "legacyConnectivity": false
            });
            wait(30);
            const controls = findChild(bar, "controlsButton");
            const network = findChild(bar, "networkButton");
            verify(controls.visible);
            verify(!findChild(bar, "vpnButton").visible);
            verify(!findChild(bar, "bluetoothButton").visible);
            compare(network.x, controls.x + controls.width);
            // Optical-gap mode: widest 23px outline plus 22px outside ink.
            compare(controls.width, 45);
            compare(controls.width - controls.opticalBounds.width, 22);
            controls.harmonySymbol = "dela";
            compare(controls.width, 45);
            compare(network.x, controls.x + controls.width);
        }

        function test_custom_bar_audio_ink_center() {
            const bar = createTemporaryObject(barComponent, fixture, {
                "profile": "ripple",
                "height": 38
            });
            const buttons = [findChild(bar, "microphoneButton"), findChild(bar, "speakerButton")];
            for (const button of buttons) {
                button.centerPitch = 38;
                button.shadowEnabled = false;
            }
            for (const muted of [false, true])
                for (const volume of [0, 0.2, 0.5, 1]) {
                    bar.on = !muted;
                    bar.volume = volume;
                    wait(20);
                    for (const button of buttons) {
                        compare(button.width, 38);
                        compare(button.height, 28);
                        compare(button.mapToItem(bar, 0, 0).y, 5);
                        const backdrop = findChild(button, "muteBackdrop");
                        compare(backdrop.width, 28);
                        compare(backdrop.height, 28);
                        compare(backdrop.x, 5);
                        compare(backdrop.y, 0);
                        compare(backdrop.visible, muted);
                        backdrop.opacity = 0;
                    }
                    wait(20);
                    const image = grabImage(fixture);
                    for (const button of buttons) {
                        const left = button.mapToItem(fixture, 0, 0).x;
                        const ink = bounds(image, left, left + button.width);
                        fuzzyCompare((ink.top + ink.bottom + 1) / 2, 19, 0.01, "normal/muted audio ink centered at production bar midpoint");
                        compare(ink.height, 14);
                        findChild(button, "muteBackdrop").opacity = 1;
                    }
                }
        }

        function bounds(image, x0 = 0, x1 = image.width) {
            let left = image.width, right = -1, top = image.height, bottom = -1;
            for (let y = 0; y < image.height; y++)
                for (let x = Math.ceil(x0); x < Math.min(image.width, x1); x++)
                    if (image.red(x, y) > 32) {
                        left = Math.min(left, x);
                        right = Math.max(right, x);
                        top = Math.min(top, y);
                        bottom = Math.max(bottom, y);
                    }
            return {
                "left": left,
                "right": right,
                "top": top,
                "bottom": bottom,
                "width": right - left + 1,
                "height": bottom - top + 1
            };
        }

        function test_ink_data() {
            const rows = [];
            for (const profile of ["waybar", "ripple"])
                for (const state of ["on", "off"])
                    for (const kind of ["vpn", "bluetooth", "wifi", "ethernet", "microphone", "speaker", "battery"])
                        rows.push({
                            "tag": profile + "-" + kind + "-" + state,
                            "profile": profile,
                            "kind": kind,
                            "on": state === "on"
                        });
            for (const profile of ["waybar", "ripple"]) {
                for (const signal of [0, 24, 25, 33, 34, 49, 50, 66, 67, 74, 75, 100, null])
                    rows.push({
                        "tag": profile + "-wifi-" + signal,
                        "profile": profile,
                        "kind": "wifi",
                        "on": true,
                        "signal": signal
                    });
                for (const volume of [0, 0.2, 0.35, 0.5, 0.7, 1])
                    rows.push({
                        "tag": profile + "-speaker-" + volume,
                        "profile": profile,
                        "kind": "speaker",
                        "on": true,
                        "volume": volume
                    });
                for (const kind of ["vpn", "bluetooth", "wifi", "battery"])
                    rows.push({
                        "tag": profile + "-" + kind + "-unknown",
                        "profile": profile,
                        "kind": kind,
                        "on": false,
                        "unknown": true
                    });
                rows.push({
                    "tag": profile + "-bluetooth-blocked",
                    "profile": profile,
                    "kind": "bluetooth",
                    "on": false,
                    "blocked": true
                });
                for (const percentage of [0, 5, 15, 50, 100])
                    rows.push({
                        "tag": profile + "-battery-charging-" + percentage,
                        "profile": profile,
                        "kind": "battery",
                        "on": true,
                        "charging": true,
                        "percentage": percentage
                    });
            }
            return rows;
        }

        function test_ink(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");

            const props = {
                "x": 28,
                "y": 23,
                "iconProfile": data.profile
            };
            let component;
            if (data.kind === "vpn") {
                component = vpn;
                props.vpnState = Vpn.view(data.unknown ? null : Tailscale.snapshot(data.on ? "connected" : "disconnected"));
            } else if (data.kind === "bluetooth") {
                component = bluetooth;
                props.bluetoothState = {
                    "available": !data.unknown,
                    "connected": data.on,
                    "power": data.blocked ? "blocked" : data.on ? "on" : "off"
                };
            } else if (data.kind === "wifi" || data.kind === "ethernet") {
                component = network;
                props.networkState = {
                    "available": !data.unknown,
                    "connected": data.on,
                    "kind": data.kind,
                    "signal": data.signal === undefined ? 100 : data.signal
                };
            } else if (data.kind === "battery") {
                component = battery;
                props.available = !data.unknown;
                props.percentage = data.percentage === undefined ? (data.on ? 100 : 0) : data.percentage;
                props.charging = !!data.charging;
                props.width = data.profile === "ripple" ? 26 : 16;
                props.height = 18;
            } else {
                component = audio;
                delete props.iconProfile;
                props.profile = data.profile;
                props.microphone = data.kind === "microphone";
                props.volume = data.volume === undefined ? 1 : data.volume;
                props.muted = !data.on;
            }
            const icon = createTemporaryObject(component, fixture, props);
            verify(icon);
            verify(waitForRendering(icon));
            const ink = bounds(grabImage(fixture));
            console.log(data.tag, "width", ink.width, "height", ink.height, "centerOffset", (ink.top + ink.bottom + 1) / 2 - (icon.y + icon.height / 2));
            verify(ink.width > 0 && ink.height > 0);
            if (data.tag.endsWith("-on") || data.tag.endsWith("-off")) {
                const widths = data.profile === "waybar" ? {
                    "vpn": [12, 14],
                    "bluetooth": [12, 11],
                    "wifi": [15, 15],
                    "ethernet": [14, 15],
                    "microphone": [10, 13],
                    "speaker": [14, 15],
                    "battery": [9, 9]
                } : {
                    "vpn": [12, 14],
                    "bluetooth": [14, 12],
                    // Same contour, now full-ink hairline rather than dim fill.
                    "wifi": [17, 18],
                    "ethernet": [14, 14],
                    "microphone": [10, 14],
                    "speaker": [18, 15],
                    "battery": [20, 20]
                };
                compare(ink.width, widths[data.kind][data.on ? 0 : 1], "approved horizontal ink width");
            }
            verify(ink.left > 0 && ink.right < fixture.width - 1);
            const expectedWidth = data.kind === "battery" ? (data.profile === "ripple" ? 26 : 16) : data.kind === "speaker" && data.profile === "ripple" ? 22 : data.kind === "speaker" || data.kind === "microphone" ? 16 : 20;
            if (data.kind === "battery" && data.profile === "ripple" && data.charging) {
                compare(ink.left, icon.x + 2, "body left edge preserved");
                compare(ink.right, icon.x + 25, "wide overlaid bolt fits fixed reserved extension");
            }
            const expectedHeight = data.kind === "speaker" && data.profile === "ripple" ? 22 : data.kind === "speaker" || data.kind === "microphone" ? 16 : 18;
            compare(icon.width, expectedWidth);
            compare(icon.height, expectedHeight);
            compare(icon.x, 28);
            compare(icon.y, 23);
            verify(ink.left >= icon.x && ink.right < icon.x + icon.width, "horizontal ink fits slot");
            verify(ink.top >= icon.y && ink.bottom < icon.y + icon.height, "vertical ink fits slot");
            if (!data.unknown)
                fuzzyCompare(ink.height, data.kind === "battery" && data.profile === "ripple" ? 12 : 14, 1, "documented optical-height tolerance");

            const sharedUnknown = data.profile === "ripple" && data.unknown && data.kind !== "battery";
            fuzzyCompare((ink.top + ink.bottom + 1) / 2, icon.y + icon.height / 2 - (sharedUnknown ? 1 : 0), 0.75, "ink follows the centred shared path or native glyph");
            const unclipped = grabImage(fixture);
            icon.clip = true;
            verify(waitForRendering(icon));
            verify(grabImage(fixture).equals(unclipped), "slot clipping must not remove any ink");
        }

        function test_tailscale_off_unknown_and_connected_data() {
            return [
                {
                    "tag": "waybar",
                    "profile": "waybar"
                },
                {
                    "tag": "custom",
                    "profile": "ripple"
                }
            ];
        }

        function test_full_bar_data() {
            const rows = [];
            for (const profile of ["waybar", "ripple"])
                for (const on of [true, false])
                    for (const percentage of [0.05, 0.15, 0.5, 1])
                        for (const charging of [true, false])
                            rows.push({
                                "tag": profile + "-" + on + "-" + percentage + "-" + charging,
                                "profile": profile,
                                "on": on,
                                "percentage": percentage,
                                "charging": charging
                            });
            return rows;
        }

        function test_full_bar(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");

            const bar = createTemporaryObject(barComponent, fixture, {
                "profile": data.profile,
                "on": data.on,
                "percentage": data.percentage,
                "charging": data.charging
            });
            verify(bar);
            const bt = findChild(bar, "bluetoothButton");
            bt.loadedContent.bluetoothState = {
                "available": true,
                "connected": data.on,
                "power": data.on ? "on" : "off"
            };
            verify(waitForRendering(bar));
            const image = grabImage(fixture);
            const row = findChild(bar, "barRow");
            compare(row.x, 8);
            compare(row.y, 4);
            const buttons = [findChild(bar, "vpnButton"), bt, findChild(bar, "networkButton"), findChild(bar, "microphoneButton"), findChild(bar, "speakerButton"), findChild(bar, "batteryButton")];
            const icons = [buttons[0].loadedContent, bt.loadedContent, buttons[2].loadedContent, findChild(buttons[3], "barAudioIcon"), findChild(buttons[4], "barAudioIcon"), findChild(bar, "batteryIcon")];
            const label = findChild(bar, "batteryPercentage");
            const labelLeft = label.mapToItem(fixture, 0, 0).x;
            for (let i = 0; i < buttons.length; i++) {
                const button = buttons[i];
                compare(button.height, 28);
                compare(button.width, button.opticalBounds.width + 22);
                if (i > 0)
                    compare(button.x + button.opticalBounds.x - (buttons[i - 1].x + buttons[i - 1].opticalBounds.x + buttons[i - 1].opticalBounds.width), 22);

                const icon = icons[i];
                compare(icon.mapToItem(bar, 0, icon.height / 2).y, i === 3 && data.profile === "ripple" ? 17.5 : 18);
                const left = button.mapToItem(fixture, 0, 0).x;
                const ink = bounds(image, left, i === 5 ? labelLeft : left + button.width);
                fuzzyCompare(ink.height, (i === 3 || i === 4) && !data.on ? 28 : i === 5 && data.profile === "ripple" ? 12 : 14, 1, "bar icon height " + i);
                fuzzyCompare((ink.top + ink.bottom + 1) / 2, 18, 0.75, "bar ink center " + i);
                if (i === 5) {
                    const textInk = bounds(image, labelLeft, labelLeft + label.width);
                    fuzzyCompare((textInk.top + textInk.bottom + 1) / 2, 18, 0.75, "percentage ink center");
                    fuzzyCompare((textInk.top + textInk.bottom) / 2, (ink.top + ink.bottom) / 2, 1, "percentage and battery ink centers");
                    verify(labelLeft - ink.right >= 3, "terminal clearance preserved, including 15%");
                }
            }
        }

        function test_audio_highlights_do_not_size_envelopes() {
            const bar = createTemporaryObject(barComponent, fixture);
            const row = findChild(bar, "barRow");
            const buttons = [findChild(bar, "microphoneButton"), findChild(bar, "speakerButton")];
            wait(20);
            const positions = row.children.map(button => {
                return button.x;
            });
            const total = bar.width;
            for (const profile of ["waybar", "ripple"])
                for (const on of [true, false, true]) {
                    bar.profile = profile;
                    bar.on = on;
                    wait(20);
                    compare(bar.width, total);
                    compare(row.children.map(button => {
                        return button.x;
                    }), positions);
                    const image = grabImage(fixture);
                    for (let i = 0; i < buttons.length; i++) {
                        const button = buttons[i];
                        const size = i === 0 ? 16 : 22;
                        compare(button.layoutBounds.width, size);
                        compare(button.layoutBounds.height, size);
                        compare(button.width, i === 0 ? 36 : 40);
                        const backdrop = findChild(button, "muteBackdrop");
                        compare(backdrop.width, 28);
                        compare(backdrop.height, 28);
                        compare(backdrop.visible, !on);
                        verify(backdrop.x >= 0 && backdrop.x + backdrop.width <= button.width);
                        compare(backdrop.y, 0);
                        const start = button.mapToItem(fixture, 0, 0);
                        if (!on) {
                            const ink = bounds(image, start.x, start.x + button.width);
                            compare(ink.width, 28, "actual inverse square width");
                            compare(ink.height, 28, "actual inverse square height");
                            compare(ink.left, start.x + backdrop.x);
                            compare(ink.top, start.y);
                        }
                        backdrop.opacity = 0;
                    }
                    wait(20);
                    const artImage = grabImage(fixture);
                    for (const button of buttons) {
                        const envelope = button.layoutBounds;
                        const start = button.mapToItem(fixture, 0, 0);
                        const ink = bounds(artImage, start.x, start.x + button.width);
                        verify(ink.width > 0);
                        verify(ink.left >= start.x + envelope.x && ink.right < start.x + envelope.x + envelope.width, "audio art fits icon envelope");
                        verify(ink.left >= start.x + button.opticalBounds.x && ink.right < start.x + button.opticalBounds.x + button.opticalBounds.width, "known audio ink fits stable optical bounds");
                        verify(ink.top >= start.y + envelope.y && ink.bottom < start.y + envelope.y + envelope.height, "audio art fits envelope height");
                        findChild(button, "muteBackdrop").opacity = 1;
                    }
                    compare(buttons[1].x + buttons[1].opticalBounds.x - (buttons[0].x + buttons[0].opticalBounds.x + buttons[0].opticalBounds.width), 22);
                }
            console.log("bar width", total, "button positions", positions.join(","), "audio widths 36,40; canvases 16,22; inverse 28; optical gap 22");
        }

        function test_states_and_reordering_preserve_envelope_gaps() {
            const bar = createTemporaryObject(barComponent, fixture);
            const row = findChild(bar, "barRow");
            const buttons = ["vpnButton", "bluetoothButton", "networkButton", "microphoneButton", "speakerButton", "batteryButton"].map(name => {
                return findChild(bar, name);
            });
            for (const order of [[0, 1, 2, 3, 4, 5], [5, 3, 0, 4, 2, 1], [1, 2, 4, 0, 5, 3]]) {
                for (const button of buttons)
                    button.parent = fixture;
                for (const index of order)
                    buttons[index].parent = row;
                wait(20);
                const positions = buttons.map(button => {
                    return button.x;
                });
                const widths = buttons.map(button => {
                    return button.width;
                });
                const total = bar.width;
                for (const profile of ["waybar", "ripple"])
                    for (const state of ["on", "off", "unknown", "error"])
                        for (const kind of ["wifi", "ethernet", "other"])
                            for (const value of [0, 0.2, 0.5, 1]) {
                                bar.profile = profile;
                                bar.on = state === "on";
                                bar.available = state !== "unknown";
                                bar.failure = state === "error" ? "Failed" : "";
                                bar.kind = kind;
                                bar.volume = value;
                                bar.percentage = [0.05, 0.15, 0.5, 1][[0, 0.2, 0.5, 1].indexOf(value)];
                                buttons[1].loadedContent.bluetoothState = {
                                    "available": bar.available,
                                    "connected": bar.on,
                                    "power": bar.on ? "on" : "blocked"
                                };
                                wait(2);
                                compare(bar.width, total);
                                const image = grabImage(fixture);
                                for (let i = 0; i < order.length; i++) {
                                    const button = buttons[order[i]];
                                    compare(button.x, positions[order[i]], "state/profile must not move neighbors");
                                    compare(button.width, widths[order[i]]);
                                    const envelope = button.layoutBounds;
                                    const left = button.mapToItem(fixture, envelope.x, 0).x;
                                    if (i > 0) {
                                        const previous = buttons[order[i - 1]];
                                        compare(button.mapToItem(fixture, button.opticalBounds.x, 0).x - previous.mapToItem(fixture, previous.opticalBounds.x + previous.opticalBounds.width, 0).x, 22);
                                    }
                                    const start = button.mapToItem(fixture, 0, 0).x;
                                    const ink = bounds(image, start, start + button.width);
                                    verify(ink.width > 0);
                                    const backdrop = findChild(button, "muteBackdrop");
                                    const highlighted = backdrop && backdrop.visible;
                                    if (!highlighted && state !== "unknown" && state !== "error") {
                                        if (button.objectName === "networkButton" && profile === "ripple" && kind === "wifi" && button.loadedContent.waves < 3) {
                                            const glyph = button.loadedContent;
                                            compare(glyph.opticalBounds.width, 17, "optical layout reservation stays unchanged");
                                            // Full-strength outline antialiasing now reaches the outer
                                            // contour's edge pixel, previously below the >32 ink cutoff.
                                            const contourLeft = glyph.mapToItem(fixture, (glyph.width - 20) / 2 + 1.515, 0).x;
                                            const contourRight = glyph.mapToItem(fixture, (glyph.width - 20) / 2 + 18.485, 0).x;
                                            verify(ink.left >= Math.floor(contourLeft) && ink.right <= Math.floor(contourRight), "outline ink stays inside the authored contour's pixel support");
                                        } else {
                                            verify(ink.left >= start + button.opticalBounds.x && ink.right < start + button.opticalBounds.x + button.opticalBounds.width, "known ink fits stable optical bounds: " + button.objectName + " " + profile + " " + state + " " + kind);
                                        }
                                    }
                                    verify(ink.left >= (highlighted ? start : left) && ink.right < (highlighted ? start + button.width : left + envelope.width), "rendered ink inside " + (highlighted ? "button" : "envelope") + ": " + button.objectName + " " + profile + " " + state);
                                    const top = button.mapToItem(fixture, 0, envelope.y).y;
                                    const buttonTop = button.mapToItem(fixture, 0, 0).y;
                                    verify(ink.top >= (highlighted ? buttonTop : top) && ink.bottom < (highlighted ? buttonTop + button.height : top + envelope.height), "vertical containment: " + button.objectName);
                                }
                                for (const button of buttons)
                                    button.clip = true;
                                wait(2);
                                verify(grabImage(fixture).equals(image), "module clipping removes no artwork: " + profile + " " + state + " " + kind + " " + value);
                                for (const button of buttons)
                                    button.clip = false;
                            }
            }
        }

        function test_tailscale_off_unknown_and_connected(data) {
            const icon = createTemporaryObject(vpn, fixture, {
                "x": 28,
                "y": 23,
                "iconProfile": data.profile
            });
            const slash = findChild(icon, "vpnOffSlash");
            verify(slash);
            const images = {};
            for (const state of ["disconnected", "unavailable", "connected"]) {
                icon.vpnState = Vpn.view(state === "unavailable" ? null : Tailscale.snapshot(state));
                verify(waitForRendering(icon));
                compare(slash.visible, state === "disconnected");
                images[state] = grabImage(fixture);
                if (state === "disconnected") {
                    slash.opacity = 0;
                    verify(waitForRendering(icon));
                    verify(!grabImage(fixture).equals(images[state]), "slash adds rendered ink");
                    slash.opacity = Qt.binding(() => {
                        return icon.slashProgress * icon.knownProgress;
                    });
                }
            }
            verify(!images.disconnected.equals(images.unavailable));
            verify(!images.disconnected.equals(images.connected));
            // The slash reaches the upper-left corner at full foreground strength.
            verify(images.disconnected.red(32, 26) > 100, "off slash is rendered at full foreground strength");
            icon.vpnState = Vpn.view(null);
            verify(waitForRendering(icon));
            verify(!slash.visible);
            verify(grabImage(fixture).equals(images.unavailable), "unavailable renders the same question mark");
        }

        name: "BarIconBounds"
        when: windowShown
    }
}
