import QtQuick
import QtTest
import ".."
import "../Network.js" as Network

Rectangle {
    id: fixture
    width: 40
    height: 40
    color: "black"

    Component {
        id: iconComponent
        NetworkIcon {
            x: 10
            y: 10
            iconProfile: "ripple"
        }
    }

    TestCase {
        name: "NetworkIcon"
        when: windowShown

        function test_ethernet_is_filled_with_transparent_contacts_data() {
            return [
                {
                    tag: "four contacts",
                    count: 4,
                    pixels: [15, 18, 21, 24]
                },
                {
                    tag: "previous three contacts",
                    count: 3,
                    pixels: [16, 20, 24]
                }
            ];
        }

        function test_ethernet_is_filled_with_transparent_contacts(data) {
            const icon = createTemporaryObject(iconComponent, fixture, {
                ethernetContacts: data.count,
                ethernetFlipped: false,
                ethernetWidthScale: 1,
                networkState: Network.view({
                    available: true,
                    connected: true,
                    kind: "ethernet"
                })
            });
            try {
                for (const background of ["black", "blue"]) {
                    fixture.color = background;
                    verify(waitForRendering(icon));
                    const image = grabImage(fixture);
                    let solidPixels = 0;
                    for (let y = 10; y < 28; y++)
                        for (let x = 10; x < 30; x++)
                            if (image.red(x, y) > 180)
                                solidPixels++;
                    verify(solidPixels > 90 && solidPixels < 140, "short contacts retain visible cutouts: " + solidPixels);
                    verify(image.red(14, 20) > 180, "port interior is filled");
                    verify(image.red(17, 24) > 180, "lower latch step is wider");
                    for (const x of data.pixels) {
                        verify(image.red(x, 13) > 180, "contacts remain enclosed at the top");
                        compare(image.red(x, 14), 0, "taller contacts start higher");
                        compare(image.red(x, 17), 0, "contacts retain transparent interiors");
                        compare(image.blue(x, 17), background === "blue" ? 255 : 0);
                        verify(image.red(x, 19) > 180, "contacts end above the port body");
                        compare(image.red(x, 15), 0);
                        compare(image.blue(x, 15), background === "blue" ? 255 : 0, "contact exposes the real background");
                    }
                }
            } finally {
                fixture.color = "black";
            }
        }

        function test_production_ethernet_keeps_flipped_contacts_transparent() {
            const icon = createTemporaryObject(iconComponent, fixture, {
                networkState: Network.view({
                    available: true,
                    connected: true,
                    kind: "ethernet"
                })
            });
            compare(icon.ethernetContacts, 4);
            compare(icon.ethernetFlipped, true);
            compare(icon.ethernetWidthScale, 0.925);
            try {
                for (const background of ["black", "blue"]) {
                    fixture.color = background;
                    verify(waitForRendering(icon));
                    const image = grabImage(fixture);
                    verify(image.red(20, 14) > 180, "flipped latch is at the top");
                    verify(image.red(20, 18) > 180, "port body stays filled");
                    for (const x of [15, 18, 21, 24]) {
                        compare(image.red(x, 22), 0, "four lower contacts remain transparent");
                        compare(image.blue(x, 22), background === "blue" ? 255 : 0);
                        verify(image.red(x, 24) > 180, "contacts remain enclosed below");
                    }
                    compare(image.red(12, 20), 0, "narrowed port retains its outer clearance");
                    compare(image.red(27, 20), 0);
                }
            } finally {
                fixture.color = "black";
            }
        }

        function test_wifi_bands_retain_signal_levels_without_resizing() {
            const icon = createTemporaryObject(iconComponent, fixture);
            for (const strength of [10, 50, 90]) {
                icon.networkState = Network.view({
                    available: true,
                    connected: true,
                    kind: "wifi",
                    signal: strength
                });
                verify(waitForRendering(icon));
                const image = grabImage(fixture);
                compare(icon.width, 20);
                compare(icon.height, 18);
                // Same bands, translated up 2px to center their ink in the root.
                verify(image.red(20, 21) > 180, "inner band filled");
                verify(image.red(20, 22) > 180, "lowest wave is filled continuously toward its point");
                const widths = [21, 23, 24].map(y => {
                    let pixels = 0;
                    for (let x = 16; x <= 24; x++)
                        if (image.red(x, y) > 20)
                            pixels++;
                    return pixels;
                });
                verify(widths[0] > widths[1] && widths[1] >= widths[2] && widths[2] > 0, "lowest wave tapers to a point: " + widths);
                compare(image.red(20, 25), 0, "no detached dot below the point");
                compare(image.red(20, 19), 0, "band separation remains transparent");
                verify((image.red(20, 17) > 180) === (strength >= 34));
                verify((image.red(20, 13) > 180) === (strength >= 67));
            }
            icon.networkState = Network.view({
                available: true,
                connected: false,
                kind: "wifi"
            });
            compare(icon.waves, 0);
        }
    }
}
