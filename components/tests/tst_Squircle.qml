import QtQuick
import QtTest
import "../Squircle.js" as Squircle

TestCase {
    name: "Squircle"
    function numbers(path) {
        return path.match(/-?\d+(?:\.\d+)?/g).map(Number);
    }
    function test_corner_points_controls_and_clamping() {
        const n = numbers(Squircle.path(2, 3, 80, 40, 16));
        compare(n.slice(0, 4), [18, 3, 66, 3]);
        fuzzyCompare(n[4], 82 - 16 * 0.0909, 0.00001);
        compare(n.slice(8, 10), [82, 19]);
        compare(n.slice(10, 12), [82, 27]);
        compare(n.slice(16, 18), [66, 43]);
        compare(n.slice(18, 20), [18, 43]);
        compare(n.slice(24, 26), [2, 27]);
        compare(n.slice(26, 28), [2, 19]);
        compare(n.slice(32, 34), [18, 3]);
        compare(Squircle.path(0, 0, 40, 24, 100), Squircle.path(0, 0, 40, 24, 12));
        compare(Squircle.path(0, 0, 40, 24, -1), Squircle.path(0, 0, 40, 24, 0));
        compare((Squircle.path(0, 0, 40, 40, 16).match(/ C /g) || []).length, 4);
    }
    function test_cubic_tracks_superellipse_at_radius_sixteen() {
        const r = 16;
        // Coordinates measured inward from the top-right corner, read from the
        // actual path's cubic, not a second implementation of path().
        const n = numbers(Squircle.path(0, 0, 2 * r, 2 * r, r));
        for (let i = 0; i <= 100; ++i) {
            const t = i / 100;
            const s = 1 - t;
            const x = s * s * s * n[2] + 3 * s * s * t * n[4] + 3 * s * t * t * n[6] + t * t * t * n[8];
            const y = s * s * s * n[3] + 3 * s * s * t * n[5] + 3 * s * t * t * n[7] + t * t * t * n[9];
            const dx = (x - r) / r;
            const dy = (r - y) / r;
            const radialError = Math.abs(Math.pow(Math.pow(dx, 4) + Math.pow(dy, 4), -0.25) - 1) * Math.hypot(x - r, r - y);
            verify(radialError < 0.12, "corner radial error " + radialError);
            if (i === 50) {
                fuzzyCompare((2 * r - x) / r, 0.1590875, 0.00001);
                fuzzyCompare(y / r, 0.1590875, 0.00001);
            }
        }
    }
}
