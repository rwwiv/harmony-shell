import ".."
import QtQuick
import QtTest
import "../components" as Shared
import "../components/PanelStyle.js" as Style
import "TailscaleFixture.js" as Tailscale

Rectangle {
    id: fixture

    width: 400
    height: 240
    color: "black"

    Component {
        id: bluetooth

        BluetoothButton {
            x: 16
            y: 14
            iconProfile: "ripple"
        }
    }

    Component {
        id: vpn

        VpnButton {
            animationsEnabled: false
            x: 16
            y: 14
            iconProfile: "ripple"
        }
    }

    TestCase {
        function cleanup() {
            fixture.color = "black";
        }

        function test_native_raster_data() {
            const rows = [];
            for (const kind of ["bluetooth", "vpn"])
                for (const state of ["on", "off"])
                    rows.push({
                        "tag": kind + "-" + state,
                        "kind": kind,
                        "state": state
                    });
            rows.push({
                "tag": "bluetooth-blocked",
                "kind": "bluetooth",
                "state": "blocked"
            });
            rows.push({
                "tag": "bluetooth-connected",
                "kind": "bluetooth",
                "state": "connected"
            });
            return rows;
        }

        function test_native_raster(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");

            const button = createTemporaryObject(data.kind === "vpn" ? vpn : bluetooth, fixture);
            verify(button);
            const icon = button.loadedContent;
            if (data.kind === "vpn")
                button.snapshot = Tailscale.snapshot(data.state === "on" ? "connected" : "disconnected");
            else
                button.snapshot = {
                    "adapters": [
                        {
                            "name": "Fixture",
                            "state": data.state === "connected" ? "on" : data.state,
                            "devices": data.state === "connected" ? [
                                {
                                    "name": "Headphones",
                                    "state": "connected"
                                }
                            ] : []
                        }
                    ]
                };
            compare(button.width, button.opticalBounds.width + 22);
            compare(button.height, 28);
            compare(icon.width, 20);
            compare(icon.height, 18);
            const origin = icon.mapToItem(button, 0, 0);
            compare(origin.x, button.layoutBounds.x - icon.layoutBounds.x);
            compare(origin.y, 5);
            for (const child of icon.children) {
                if (!child.visible)
                    continue;

                compare(child.scale, 1);
                compare(child.x, data.kind === "bluetooth" ? 2 : 0);
                compare(child.y, data.kind === "bluetooth" ? 1 : 0);
            }
            verify(waitForRendering(button));
            const image = grabImage(fixture);
            let left = image.width, right = -1, top = image.height, bottom = -1;
            let antialiased = 0;
            for (let y = 0; y < image.height; y++) {
                for (let x = 0; x < image.width; x++) {
                    const red = image.red(x, y);
                    if (red > 32) {
                        left = Math.min(left, x);
                        right = Math.max(right, x);
                        top = Math.min(top, y);
                        bottom = Math.max(bottom, y);
                    }
                    if (red > 32 && red < 190)
                        antialiased++;
                }
            }
            const p = icon.mapToItem(fixture, 0, 0);
            console.log(data.tag, "ink", right - left + 1, bottom - top + 1, "centerOffset", (top + bottom + 1) / 2 - (p.y + 9));
            fuzzyCompare(bottom - top + 1, 14, 1);
            fuzzyCompare((top + bottom + 1) / 2, p.y + 9, 0.5);
            verify(left >= p.x && right < p.x + 20);
            verify(top >= p.y && bottom < p.y + 18);
            verify(antialiased > 4, "diagonals retain antialiasing");
            if (data.kind === "bluetooth") {
                if (data.state === "off" || data.state === "blocked") {
                    for (let i = 3; i < 13; i++)
                        verify(image.red(p.x + 2 + i, p.y + 1 + i) >= 220, "bar retains continuous full-weight off slash at " + i);
                }
                // Outer spine starts at local x=7; no fractional-transform fringe.
                compare(image.red(p.x + 8, p.y + 4), 0);
                verify(image.red(p.x + 9, p.y + 4) >= 220, "solid spine pixel");
            } else {
                // Shield rim stays solid; interior stays open on both sides.
                for (const y of [6, 7]) {
                    compare(image.red(p.x + 3, p.y + y), 0);
                    verify(image.red(p.x + 4, p.y + y) >= 220);
                    verify(image.red(p.x + 5, p.y + y) >= 220 || data.state === "off");
                    compare(image.red(p.x + 16, p.y + y), 0);
                    verify(image.red(p.x + 15, p.y + y) >= 220);
                    verify(image.red(p.x + 14, p.y + y) >= 220);
                    compare(image.red(p.x + 12, p.y + y), 0);
                }
            }
            icon.clip = true;
            verify(waitForRendering(icon));
            verify(grabImage(fixture).equals(image), "root clipping removes no ink");
        }

        function test_bluetooth_markers_and_counters() {
            const button = createTemporaryObject(bluetooth, fixture, {
                "snapshot": {
                    "adapters": [
                        {
                            "name": "Fixture",
                            "state": "on",
                            "devices": []
                        }
                    ]
                }
            });
            verify(waitForRendering(button));
            const idle = grabImage(fixture);
            const icon = button.loadedContent;
            const p = icon.mapToItem(fixture, 2, 1);
            // Small triangular counters include diagonal coverage at this pixel.
            verify(idle.red(p.x + 9, p.y + 5) < 80, "upper counter stays open");
            verify(idle.red(p.x + 9, p.y + 10) < 80, "lower counter stays open");
            button.snapshot = {
                "adapters": [
                    {
                        "name": "Fixture",
                        "state": "on",
                        "devices": [
                            {
                                "name": "Headphones",
                                "state": "connected"
                            }
                        ]
                    }
                ]
            };
            verify(waitForRendering(button));
            const connected = grabImage(fixture);
            for (const x of [1, 14]) {
                compare(idle.red(p.x + x, p.y + 7), 0);
                verify(connected.red(p.x + x, p.y + 7) >= 220, "connected marker stays solid");
            }
        }

        function test_bluetooth_bar_header_state_and_slash_parity() {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");

            const button = createTemporaryObject(bluetooth, fixture);
            const menu = createTemporaryObject(button.menuComponent, fixture, {
                "x": 64,
                "y": 14,
                "width": 328
            });
            const header = findChild(menu, "popupHeader");
            verify(header);
            for (const state of ["off", "on", "blocked", "on", "off"]) {
                button.snapshot = {
                    "adapters": [
                        {
                            "name": "Fixture",
                            "state": state,
                            "devices": []
                        }
                    ]
                };
                verify(waitForRendering(button));
                const barIcon = button.loadedContent;
                const headerIcon = header.loadedIcon;
                compare(headerIcon.color, Shared.PopupStyle.foreground);
                compare(barIcon.bluetoothState.power, state);
                compare(headerIcon.bluetoothState.power, state);
                compare(barIcon.off, headerIcon.off);
                const shaded = grabImage(fixture);
                if (barIcon.off) {
                    for (const icon of [barIcon, headerIcon]) {
                        for (let i = 3; i < 13; i++) {
                            const p = icon.mapToItem(fixture, 2 + i, 1 + i);
                            const x = Math.floor(p.x), y = Math.floor(p.y);
                            // The 26px fit places native centres between pixels.
                            const red = Math.max(shaded.red(x, y), shaded.red(x + 1, y), shaded.red(x, y + 1), shaded.red(x + 1, y + 1));
                            // Header ink follows the semantic popup palette;
                            // the bar keeps its independent #e0e0e0 ink.
                            verify(red >= Math.round(icon.color.r * 255) - 4, state + " bar/header slash stays solid at " + i);
                        }
                    }
                }
                button.shadowEnabled = false;
                verify(waitForRendering(button));
                verify(grabImage(fixture).equals(shaded), "shadow preserves Bluetooth foreground on black");
                button.shadowEnabled = true;
            }
        }

        function test_bluetooth_deferred_startup_data() {
            return [
                {
                    "tag": "off-shadow",
                    "state": "off",
                    "shadow": true
                },
                {
                    "tag": "blocked-shadow",
                    "state": "blocked",
                    "shadow": true
                },
                {
                    "tag": "off-plain",
                    "state": "off",
                    "shadow": false
                }
            ];
        }

        function test_bluetooth_deferred_startup(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");

            const button = createTemporaryObject(bluetooth, fixture, {
                "shadowEnabled": data.shadow
            });
            const icon = button.loadedContent;
            compare(icon.custom, false);
            verify(waitForRendering(button));
            Qt.callLater(function () {
                button.snapshot = {
                    "adapters": [
                        {
                            "name": "Fixture",
                            "state": data.state,
                            "devices": []
                        }
                    ]
                };
            });
            tryCompare(icon, "custom", true);
            compare(icon.off, true);
            verify(waitForRendering(button));
            const first = grabImage(fixture);
            const p = icon.mapToItem(fixture, 2, 1);
            for (let i = 3; i < 13; i++)
                verify(first.red(p.x + i, p.y + i) >= 220, "startup slash stays solid at " + i);
            wait(100);
            verify(grabImage(fixture).equals(first), "startup artwork remains stable after shadow settles");
            button.shadowEnabled = !data.shadow;
            verify(waitForRendering(button));
            verify(grabImage(fixture).equals(first), "shadow toggle preserves startup foreground on black");
        }

        function test_bluetooth_transparent_slash_clearance() {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");

            fixture.color = "blue";
            const icon = createTemporaryObject(bluetoothArtwork, fixture);
            verify(icon);
            verify(waitForRendering(icon));
            const active = grabImage(fixture);
            icon.bluetoothState = {
                "available": true,
                "power": "off",
                "connected": false
            };
            verify(waitForRendering(icon));
            const off = grabImage(fixture);
            const p = icon.mapToItem(fixture, 2, 1);
            for (const y of [5, 9]) {
                verify(active.red(p.x + 7, p.y + y) > 150, "active spine crosses future clearance");
                verify(off.red(p.x + 7, p.y + y) < 45, "rune detached from slash on both sides");
                verify(off.blue(p.x + 7, p.y + y) > 240, "clearance exposes blue background");
            }
            for (let i = 3; i < 13; i++)
                verify(off.red(p.x + i, p.y + i) >= 220, "continuous full-weight 45 degree slash");
            for (let y = 0; y < 16; y++) {
                for (let x = 0; x < 16; x++) {
                    if (Math.abs(y - x) > 3.5) {
                        // CurveRenderer re-tessellates diagonal fringes when cut.
                        // Compare solid ink/background, not fractional edge coverage.
                        const red = active.red(p.x + x, p.y + y);
                        if (red > 0 && red < 224)
                            continue;

                        for (const channel of ["red", "green", "blue"])
                            fuzzyCompare(off[channel](p.x + x, p.y + y), active[channel](p.x + x, p.y + y), 2, "rune unchanged outside clearance at " + x + "," + y);
                    }
                }
            }
            icon.bluetoothState = {
                "available": true,
                "power": "blocked",
                "connected": false
            };
            // Identical derived properties need not schedule another frame.
            compare(icon.off, true);
            verify(grabImage(fixture).equals(off), "blocked and disabled share exact artwork");
        }

        function test_vpn_open_interior_without_check() {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");

            fixture.color = "blue";
            const icon = createTemporaryObject(vpnArtwork, fixture);
            verify(waitForRendering(icon));
            const current = grabImage(fixture);
            for (let y = 6; y <= 10; y++)
                for (let x = 7; x <= 12; x++) {
                    verify(current.red(16 + x, 14 + y) < 80, "interior has no fill or checkmark");
                    verify(current.blue(16 + x, 14 + y) > 240, "interior exposes background");
                }
            for (const x of [4, 15])
                verify(current.red(16 + x, 14 + 7) >= 220, "outline remains full weight");
        }

        function test_vpn_shared_header_keeps_family_union_and_native_artwork() {
            const button = createTemporaryObject(vpn, fixture);
            const controller = createTemporaryObject(vpnController, fixture);
            const menu = createTemporaryObject(vpnMenu, fixture, {
                controller: controller
            });
            const header = findChild(menu, "popupHeader");
            const title = header.titleLabel;
            const leading = menu.mapToItem(fixture, 0, 0).x;
            let titleEdge = -1;
            let union = null;
            const images = [];
            for (const state of ["connected", "disconnected", "unknown"]) {
                const snapshot = state === "unknown" ? null : Tailscale.snapshot(state);
                controller.snapshot = snapshot;
                controller.available = snapshot !== null;
                button.snapshot = snapshot;
                verify(waitForRendering(menu));
                const icon = header.loadedIcon;
                const bar = button.loadedContent;
                compare(icon.implicitWidth, bar.implicitWidth);
                compare(icon.implicitHeight, bar.implicitHeight);
                compare(icon.off, bar.off);
                compare(icon.unknown, bar.unknown);
                const bounds = icon.mapToItem(header, 0, 0, icon.implicitWidth, icon.implicitHeight);
                fuzzyCompare(Math.max(bounds.width, bounds.height), Style.popupCompactHeaderIconSize, 0.01);
                fuzzyCompare(icon.mapToItem(fixture, icon.headerOpticalBounds.x, 0).x, leading, 0.01);
                if (union === null) {
                    union = icon.headerOpticalBounds;
                    titleEdge = title.mapToItem(fixture, 0, 0).x;
                }
                compare(icon.headerOpticalBounds, union);
                compare(title.mapToItem(fixture, 0, 0).x, titleEdge);
                verify(waitForRendering(header));
                images.push(grabImage(fixture));
            }
            const inkWidth = Math.ceil(header.textOffset - header.iconOpticalGap);
            const origin = header.mapToItem(fixture, 0, 0);
            for (let pair = 0; pair < 2; ++pair) {
                let changed = 0;
                for (let y = 0; y < header.height; ++y)
                    for (let x = 0; x < inkWidth; ++x)
                        if (images[pair].pixel(origin.x + x, origin.y + y) !== images[pair + 1].pixel(origin.x + x, origin.y + y))
                            ++changed;
                verify(changed > 0, "Header artwork changes independently of its text and switch");
            }
            compare(controller.calls.length, 0);
        }

        name: "BluetoothVpnRaster"
        when: windowShown

        Component {
            id: bluetoothArtwork

            BluetoothIcon {
                x: 16
                y: 14
                width: 20
                height: 18
                iconProfile: "ripple"
                bluetoothState: ({
                        "available": true,
                        "power": "on",
                        "connected": false
                    })
            }
        }

        Component {
            id: vpnController
            VpnPanelFixture {}
        }

        Component {
            id: vpnMenu
            VpnMenu {
                x: 64
                y: 14
                width: 328
                animationsEnabled: false
                iconProfile: "ripple"
            }
        }

        Component {
            id: vpnArtwork

            VpnIcon {
                animationsEnabled: false
                x: 16
                y: 14
                width: 20
                height: 18
                iconProfile: "ripple"
                vpnState: ({
                        "connected": true,
                        "partial": false
                    })
            }
        }
    }
}
