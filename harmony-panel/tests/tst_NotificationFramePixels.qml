import QtQuick
import QtQuick.Window
import QtTest
import ".." as Panel

Rectangle {
    id: scene
    // The offscreen GL scissor can retain logical dimensions at fractional DPR.
    // Keep both specimens within it; 384 logical pixels are integral at each
    // exercised scale (1, 4/3, 2), preserving their within-buffer pixel phase.
    width: 1920
    height: 600
    color: "#181615"
    readonly property real dpr: Screen.devicePixelRatio
    readonly property real boost: Math.max(1, Math.min(1.25, Math.sqrt(2 / dpr)))
    Panel.OsdPresentation {
        id: reference
        x: 24
        y: 24 + 384
        sizeScale: scene.boost
        animationsEnabled: false
        snapshot: ({
                kind: "brightness",
                level: 0.5,
                muted: false,
                text: ""
            })
    }
    Panel.NotificationCard {
        id: card
        x: 498 + (2880 - 300 * scene.boost - 24) % (1 / scene.dpr)
        y: 62 + 384
        sizeBoost: scene.boost
        frameDevicePixelRatio: scene.dpr
        animationsEnabled: false
        entry: ({
                key: 1,
                summary: "Notification",
                urgency: 2,
                expireTimeout: 0,
                count: 1,
                members: [true],
                actions: [],
                hints: {}
            })
    }
    TestCase {
        name: "NotificationFramePixels"
        when: windowShown
        function mismatches() {
            const image = grabImage(scene);
            const ratio = scene.dpr;
            const osd = reference.children[0];
            const p = osd.mapToItem(scene, 0, 0);
            const q = card.paintedItem.mapToItem(scene, 0, 0);
            const width = Math.ceil(card.width * ratio);
            const height = Math.ceil(card.height * ratio);
            let count = 0;
            let first = "";
            for (let y = 0; y <= height; ++y) {
                for (let x = 0; x <= width; ++x) {
                    if (Math.min(x, y, width - x, height - y) > 3)
                        continue;
                    const a = image.pixel(Math.floor(p.x * ratio) + x, Math.floor(p.y * ratio) + y);
                    const b = image.pixel(Math.floor(q.x * ratio) + x, Math.floor(q.y * ratio) + y);
                    const delta = Math.max(Math.abs(a.r - b.r), Math.abs(a.g - b.g), Math.abs(a.b - b.b), Math.abs(a.a - b.a));
                    // Allow one channel step for rounding at separate scene positions.
                    if (delta > 1 / 255 + 0.00001) {
                        count++;
                        if (!first)
                            first = x + "," + y + " " + a + " vs " + b;
                    }
                }
            }
            return {
                count: count,
                first: first
            };
        }
        function test_aligned_perimeter_matches_osd() {
            verify(waitForRendering(scene));
            if (Math.abs(scene.dpr - 4 / 3) < 0.00001) {
                card.frameDevicePixelRatio = 0;
                verify(mismatches().count > 0, "unaligned fractional frame must reproduce the defect");
                card.frameDevicePixelRatio = scene.dpr;
            }
            const result = mismatches();
            compare(result.count, 0, "perimeter mismatches, first: " + result.first);
        }
    }
}
