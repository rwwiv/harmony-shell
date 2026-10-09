import QtQuick
import QtTest
import "../Battery.js" as Battery

TestCase {
    name: "Battery"

    function snapshot(overrides) {
        return Object.assign({
            ready: true,
            present: true,
            percentage: 0.5,
            state: "Discharging",
            rateWatts: 12.3,
            secondsToEmpty: 5400,
            secondsToFull: 1200,
            capacityWh: 60,
            onBattery: true
        }, overrides || {});
    }

    function test_unready_absent_and_invalid_percentage() {
        const unknown = Battery.view(null);
        verify(unknown.visible);
        verify(!unknown.available);
        compare(unknown.percentageText, "?");
        compare(unknown.summary, "Battery unavailable");
        verify(!Battery.view(snapshot({
            present: false
        })).visible);
        for (const value of [NaN, Infinity, null, undefined, "50"])
            compare(Battery.view(snapshot({
                percentage: value
            })).percentageText, "?");
        compare(Battery.view(snapshot({
            percentage: -1
        })).percentageText, "0%");
        compare(Battery.view(snapshot({
            percentage: 2
        })).percentageText, "100%");
        compare(Battery.view(snapshot({
            percentage: 0.567
        })).percentageText, "57%");
    }

    function test_thresholds_data() {
        return [
            {
                tag: "critical",
                level: 0.15,
                color: "#DE6E7C"
            },
            {
                tag: "warning",
                level: 0.25,
                color: "#D68C67"
            },
            {
                tag: "above-critical",
                level: 0.1501,
                color: "#D68C67"
            },
            {
                tag: "above-warning",
                level: 0.2501,
                color: "#e0e0e0"
            },
            {
                tag: "empty-discharging",
                level: 0,
                color: "#DE6E7C"
            }
        ];
    }

    function test_thresholds(data) {
        compare(Battery.view(snapshot({
            percentage: data.level
        })).color, data.color);
        for (const state of ["Charging", "Unknown", "Empty", "FullyCharged", "PendingCharge", "PendingDischarge"])
            compare(Battery.view(snapshot({
                percentage: data.level,
                state: state
            })).color, "#e0e0e0");
    }

    function test_state_selects_only_reported_rate_and_eta() {
        const discharge = Battery.view(snapshot({
            rateWatts: -12.3
        }));
        compare(discharge.lines, ["50% · Discharging", "12.3 W · Discharging", "1h 30m remaining", "60.0 Wh capacity"]);
        const charge = Battery.view(snapshot({
            state: "Charging",
            onBattery: false
        }));
        verify(charge.charging);
        verify(charge.plugged);
        compare(charge.lines[2], "20m until full");
        for (const state of ["Unknown", "Empty", "FullyCharged", "PendingCharge", "PendingDischarge", "bad"])
            compare(Battery.view(snapshot({
                state: state
            })).lines.length, 2);
        for (const value of [0, -1, NaN, Infinity, null, undefined]) {
            const result = Battery.view(snapshot({
                secondsToEmpty: value,
                rateWatts: NaN,
                capacityWh: value
            }));
            compare(result.lines, ["50% · Discharging"]);
        }
        compare(Battery.duration(30), "<1m");
        compare(Battery.duration(3600), "1h");
        compare(Battery.view(snapshot({
            secondsToEmpty: 0
        })).lines.length, 3, "capacity and rate must not produce a guessed ETA");
    }

    function test_hold_requires_confirmed_kernel_snapshot_and_compatible_native_state() {
        for (const state of ["PendingCharge", "FullyCharged", "Unknown", "Charging", "Discharging", "PendingDischarge", "Empty", "bad"])
            for (const onBattery of [false, true, undefined, null]) {
                const view = Battery.view(snapshot({
                    state: state,
                    onBattery: onBattery,
                    holdSnapshot: {
                        known: true,
                        holding: true
                    }
                }));
                const holding = ["PendingCharge", "FullyCharged"].includes(state) && onBattery === false;
                compare(view.holding, holding, state + ": " + onBattery);
                compare(view.plugged, onBattery === false);
                compare(Battery.glyph(view.available, view.percentage, view.charging, view.holding) === "󱐥", holding);
            }
        for (const missing of [
            {
                ready: false
            },
            {
                present: false
            },
            {
                percentage: null
            }
        ])
            verify(!Battery.view(snapshot(Object.assign({
                state: "PendingCharge",
                onBattery: false,
                holdSnapshot: {
                    known: true,
                    holding: true
                }
            }, missing))).holding);
        for (const holdSnapshot of [null, undefined,
            {},
            {
                known: false,
                holding: true
            },
            {
                known: true,
                holding: false
            }
        ])
            for (const state of ["PendingCharge", "FullyCharged"])
                verify(!Battery.view(snapshot({
                    state: state,
                    onBattery: false,
                    holdSnapshot: holdSnapshot
                })).holding);
    }

    function test_full_upower_readback_does_not_infer_sysfs_hold() {
        // Read-only DisplayDevice snapshot, 2026-09-30: State=4, Percentage=100,
        // OnBattery=false, despite Linux BAT0/status being "Not charging".
        const view = Battery.view(snapshot({
            state: "FullyCharged",
            percentage: 1,
            onBattery: false
        }));
        verify(view.plugged);
        verify(!view.holding);
        compare(Battery.glyph(view.available, view.percentage, view.charging, view.holding), "󱊣");
        const confirmed = Battery.view(snapshot({
            state: "FullyCharged",
            percentage: 1,
            onBattery: false,
            holdSnapshot: {
                known: true,
                holding: true
            }
        }));
        verify(confirmed.holding);
        compare(confirmed.state, "FullyCharged");
        compare(confirmed.lines[0], "100% · Plugged (Hold)");
        compare(Battery.glyph(confirmed.available, confirmed.percentage, confirmed.charging, confirmed.holding), "󱐥");
    }

    function test_glyphs() {
        const levels = [0, 25, 50, 75, 100];
        const normal = ["󰂎", "󱊡", "󱊢", "󱊣", "󱊣"];
        const charging = ["󰢟", "󱊤", "󱊥", "󱊦", "󱊦"];
        for (let i = 0; i < levels.length; i++) {
            compare(Battery.glyph(true, levels[i], false, false), normal[i]);
            compare(Battery.glyph(true, levels[i], true, true), charging[i]);
        }
        compare(Battery.glyph(true, 50, false, true), "󱐥");
        compare(Battery.glyph(false, 0, false, false), "?");
    }
}
