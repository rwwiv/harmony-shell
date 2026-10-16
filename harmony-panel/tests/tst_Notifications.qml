import QtQuick
import QtTest
import "../Notifications.js" as Rules

TestCase {
    name: "Notifications"
    function test_lifetime_data() {
        const rows = [];
        for (const urgency of [0, 1, 2]) {
            for (const timeout of [-1, 0, 17, 5000, 30000]) {
                for (const transient of [false, true]) {
                    for (const resident of [false, true])
                        rows.push({tag: [urgency, timeout, transient, resident].join("/"), urgency: urgency, timeout: timeout, transient: transient, resident: resident});
                }
            }
        }
        return rows;
    }
    function test_lifetime(row) {
        compare(Rules.lifetime(row.urgency, row.timeout), row.urgency === 2 || row.timeout === 0 ? 0 : row.timeout > 0 ? row.timeout : 5000);
    }
    function test_dnd_fullscreen_and_missed_data() {
        const rows = [];
        for (const app of ["notify-send", "Notify-send", "Harmony", "Slack"]) {
            for (const urgency of [0, 1, 2]) {
                for (const dnd of [false, true]) {
                    for (const fullscreen of [false, true, null])
                        rows.push({tag: [app, urgency, dnd, fullscreen].join("/"), app: app, urgency: urgency, dnd: dnd, fullscreen: fullscreen});
                }
            }
        }
        return rows;
    }
    function test_dnd_fullscreen_and_missed(row) {
        const value = {appName: row.app, urgency: row.urgency, transient: false};
        const held = (row.dnd && row.app !== "notify-send") || (row.fullscreen === true && row.urgency !== 2);
        compare(Rules.held(value, row.dnd, row.fullscreen), held);
        compare(Rules.missed(value, false, held), held);
        verify(!Rules.missed(value, true, held));
        value.transient = true;
        verify(!Rules.missed(value, false, held));
    }
    function test_coalescing_and_replace_keys() {
        const value = {appName: "app", summary: "title", body: "body", hints: {"x-dunst-stack-tag": "tag"}};
        compare(Rules.coalescingKey(value), Rules.coalescingKey(Object.assign({}, value)));
        verify(Rules.coalescingKey(value) !== Rules.coalescingKey(Object.assign({}, value, {body: "different"})));
        verify(Rules.replacementKey(value) !== Rules.replacementKey(Object.assign({}, value, {appName: "other"})));
        compare(Rules.replacementKey(value), Rules.replacementKey(Object.assign({}, value, {hints: {"x-canonical-private-synchronous": "tag"}})));
        compare(Rules.replacementKey({appName: "app"}), "");
    }
    function test_overflow_never_closes_and_preserves_critical() {
        const entries = [0, 1, 2, 3, 4, 5].map(key => ({key: key, urgency: key === 5 ? 2 : 1}));
        compare(Rules.overflow(entries, 5).map(value => value.key), [0, 1, 2, 3, 5]);
        compare(Rules.overflow(entries, 5, entries.slice(1)).map(value => value.key), [0, 1, 2, 3, 5]);
        compare(entries.length, 6);
        const critical = entries.map(entry => ({key: entry.key, urgency: 2}));
        compare(Rules.overflow(critical, 5).map(value => value.key), [1, 2, 3, 4, 5]);
        compare(Rules.overflow(critical, 5, critical.slice(1)).map(value => value.key), [1, 2, 3, 4, 5]);
    }
    function test_hold_counting_data() {
        const rows = [];
        for (const list of [false, true]) {
            for (const drawn of [false, true]) {
                for (const frozen of [false, true]) {
                    for (const yielded of [false, true]) {
                        for (const held of [false, true])
                            rows.push({tag: [list, drawn, frozen, yielded, held].join("/"), list: list, drawn: drawn, frozen: frozen, yielded: yielded, held: held});
                    }
                }
            }
        }
        return rows;
    }
    function test_hold_counting(row) {
        compare(Rules.countsHold({}, row.list, row.drawn, row.frozen, row.yielded, row.held), !row.list && (row.held || (row.drawn && !row.frozen && !row.yielded)));
        compare(Rules.resume(10), 1200);
        compare(Rules.resume(3000), 3000);
    }
    function test_absolute_received_time() {
        const now = new Date(2026, 9, 15, 18, 0);
        compare(Rules.receivedTime(new Date(2026, 9, 15, 9, 7), now), "09:07");
        compare(Rules.receivedTime(new Date(2026, 9, 9, 23, 59), now), "Fri");
        compare(Rules.receivedTime(new Date(2026, 9, 8, 23, 59), now), "8 Oct");
        compare(Rules.receivedTime(new Date(2025, 11, 31), now), "31 Dec");
    }
    function test_body_safe_subset() {
        compare(Rules.safeBody('<b>x</b><i>i</i><u>u</u><br/><a href="evil">link</a><img src="evil"><script>x</script>&amp;'), '<b>x</b><i>i</i><u>u</u><br/>linkx&amp;');
        compare(Rules.safeBody('<b onclick="evil">x</b>'), 'x</b>');
        compare(Rules.plainBody('<b>&lt;x&gt;&amp;</b>'), '<x>&');
    }
    function test_seen_entries_and_freeze_yields_never_become_missed() {
        const ordinary = {appName: "Slack", urgency: 1, transient: false};
        verify(Rules.missed(ordinary, false, Rules.held(ordinary, true, false)));
        verify(Rules.missed(ordinary, false, Rules.held(ordinary, false, true)));
        verify(!Rules.missed(ordinary, true, true));
        verify(!Rules.missed(ordinary, false, false));
        ordinary.transient = true;
        verify(!Rules.missed(ordinary, false, true));
        verify(!Rules.countsHold(ordinary, true, true, false, false, false));
    }
}
