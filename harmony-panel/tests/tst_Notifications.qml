import QtQuick
import QtTest
import "../Notifications.js" as Rules

TestCase {
    name: "Notifications"
    function test_preview_omits_only_matching_artwork_data() {
        return [
            {tag: "theme-name", image: "image://icon/mail?fallback=", icon: "mail", artwork: "image://icon/mail", expected: ""},
            {tag: "file-url", image: "file:///icons/mail%20app.png", icon: "/icons/mail app.png", artwork: "", expected: ""},
            {tag: "provider-file", image: "image://icon//icons/mail.png?fallback=", icon: "/icons/mail.png", artwork: "", expected: ""},
            {tag: "desktop-fallback", image: "image://icon/mail?fallback=", icon: "", artwork: "image://icon/mail", expected: ""},
            {tag: "distinct-photo", image: "file:///photos/mail.png", icon: "/icons/mail.png", artwork: "image://icon/mail", expected: "file:///photos/mail.png"},
            {tag: "distinct-avatar", image: "image://qsimage/123", icon: "mail", artwork: "image://icon/mail", expected: "image://qsimage/123"},
            {tag: "missing", image: "", icon: "mail", artwork: "image://icon/mail", expected: ""},
            {tag: "malformed-url", image: "file:///photo%zz.png", icon: "mail", artwork: "", expected: "file:///photo%zz.png"}
        ];
    }
    function test_preview_omits_only_matching_artwork(row) {
        compare(Rules.previewImage(row.image, row.icon, row.artwork), row.expected);
    }
    function test_lifetime_data() {
        const rows = [];
        for (const urgency of [0, 1, 2]) {
            for (const timeout of [-1, 0, 17, 5000, 30000]) {
                for (const transient of [false, true]) {
                    for (const resident of [false, true])
                        rows.push({
                            tag: [urgency, timeout, transient, resident].join("/"),
                            urgency: urgency,
                            timeout: timeout,
                            transient: transient,
                            resident: resident
                        });
                }
            }
        }
        return rows;
    }
    function test_lifetime(row) {
        compare(Rules.lifetime(row.urgency, row.timeout), row.urgency === 2 || row.timeout === 0 ? 0 : row.timeout > 0 ? row.timeout : 5000);
    }
    function test_dnd_and_missed_data() {
        const rows = [];
        for (const app of ["notify-send", "Notify-send", "Harmony", "Slack"]) {
            for (const urgency of [0, 1, 2]) {
                for (const dnd of [false, true])
                    rows.push({
                        tag: [app, urgency, dnd].join("/"),
                        app: app,
                        urgency: urgency,
                        dnd: dnd
                    });
            }
        }
        return rows;
    }
    function test_dnd_and_missed(row) {
        const value = {
            appName: row.app,
            urgency: row.urgency,
            transient: false
        };
        const held = row.dnd && row.app !== "notify-send";
        compare(Rules.held(value, row.dnd), held);
        compare(Rules.missed(value, false, held), held);
        verify(!Rules.missed(value, true, held));
        value.transient = true;
        verify(!Rules.missed(value, false, held));
    }
    function test_coalescing_and_replace_keys() {
        const value = {
            appName: "app",
            summary: "title",
            body: "body",
            hints: {
                "x-dunst-stack-tag": "tag"
            }
        };
        compare(Rules.coalescingKey(value), Rules.coalescingKey(Object.assign({}, value)));
        verify(Rules.coalescingKey(value) !== Rules.coalescingKey(Object.assign({}, value, {
            body: "different"
        })));
        verify(Rules.replacementKey(value) !== Rules.replacementKey(Object.assign({}, value, {
            appName: "other"
        })));
        compare(Rules.replacementKey(value), Rules.replacementKey(Object.assign({}, value, {
            hints: {
                "x-canonical-private-synchronous": "tag"
            }
        })));
        compare(Rules.replacementKey({
            appName: "app"
        }), "");
    }
    function test_source_groups_use_desktop_identity_then_app_name_without_mutation() {
        const entries = [
            {
                key: 1,
                received: 1,
                appName: "Mail",
                desktopEntry: "org.mail.desktop"
            },
            {
                key: 2,
                received: 4,
                appName: "Other",
                desktopEntry: "org.other"
            },
            {
                key: 3,
                received: 3,
                appName: "Renamed Mail",
                desktopEntry: "org.mail"
            },
            {
                key: 4,
                received: 2,
                appName: "Mail"
            },
            {
                key: 5,
                received: 5
            }
        ];
        const before = JSON.stringify(entries);
        const groups = Rules.sourceGroups(entries);
        compare(groups.map(group => group.key), ["app:", "desktop:org.other", "desktop:org.mail", "app:Mail"]);
        compare(groups[0].name, "Notifications");
        compare(groups[2].name, "Renamed Mail");
        compare(groups[2].entries.map(entry => entry.key), [3, 1]);
        compare(JSON.stringify(entries), before);
        compare(Rules.sourceKey({
            appName: "org.mail"
        }), "app:org.mail");
        compare(Rules.sourceKey({
            desktopEntry: " org.mail.desktop "
        }), "desktop:org.mail");
    }
    function test_source_display_names_prefer_desktop_metadata_and_normalize_only_app_ids() {
        const slack = {
            appName: "com.slack.Slack",
            desktopEntry: "com.slack.Slack.desktop"
        };
        const key = Rules.sourceKey(slack);
        compare(Rules.sourceName(slack, " Slack "), "Slack");
        compare(Rules.sourceName(slack, null), "Slack");
        compare(Rules.sourceName(slack), "Slack");
        compare(Rules.sourceName({
            appName: "org.gnome.Calculator"
        }), "Calculator");
        compare(Rules.sourceName({
            desktopEntry: "io.example.my_app.desktop"
        }), "My app");
        compare(Rules.sourceName({
            appName: "notify-send"
        }), "notify-send");
        compare(Rules.sourceName({
            appName: "ntfy.sh"
        }), "ntfy.sh");
        compare(Rules.sourceName({
            appName: "KDE Connect"
        }), "KDE Connect");
        compare(Rules.sourceName({
            appName: "",
            desktopEntry: ""
        }), "Notifications");
        compare(Rules.sourceKey(slack), key);
        compare(slack.appName, "com.slack.Slack");
    }
    function test_overflow_never_closes_and_preserves_critical() {
        const entries = [0, 1, 2, 3, 4, 5].map(key => ({
                    key: key,
                    urgency: key === 5 ? 2 : 1
                }));
        compare(Rules.overflow(entries, 5).map(value => value.key), [0, 1, 2, 3, 5]);
        compare(Rules.overflow(entries, 5, entries.slice(1)).map(value => value.key), [0, 1, 2, 3, 5]);
        compare(entries.length, 6);
        const critical = entries.map(entry => ({
                    key: entry.key,
                    urgency: 2
                }));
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
                            rows.push({
                                tag: [list, drawn, frozen, yielded, held].join("/"),
                                list: list,
                                drawn: drawn,
                                frozen: frozen,
                                yielded: yielded,
                                held: held
                            });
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
        const ordinary = {
            appName: "Slack",
            urgency: 1,
            transient: false
        };
        verify(Rules.missed(ordinary, false, Rules.held(ordinary, true)));
        verify(!Rules.missed(ordinary, false, Rules.held(ordinary, false)));
        verify(!Rules.missed(ordinary, true, true));
        verify(!Rules.missed(ordinary, false, false));
        ordinary.transient = true;
        verify(!Rules.missed(ordinary, false, true));
        verify(!Rules.countsHold(ordinary, true, true, false, false, false));
    }
    function test_checkpoint_caps_only_history_and_removes_authority() {
        const entries = [];
        for (let index = 0; index < 160; index++) {
            entries.push({
                appName: "app",
                summary: String(index),
                body: "<b>body</b>",
                urgency: 1,
                expireTimeout: 0,
                received: index,
                count: 1,
                remaining: 0,
                members: index < 60 ? [
                    {}
                ] : [],
                recoveryPending: index >= 60 && index < 110,
                actions: [
                    {
                        identifier: "default"
                    }
                ],
                hints: {
                    value: 10
                }
            });
        }
        entries.push(Object.assign({}, entries[0], {
            transient: true
        }));
        const text = Rules.checkpoint(entries).text;
        const recovered = Rules.recover(text).entries;
        compare(recovered.length, 160);
        compare(recovered.filter(entry => entry.recoveryPending).length, 110);
        compare(new Set(recovered.map(entry => entry.key)).size, 160);
        verify(recovered.every(entry => entry.key < 0 && !entry.members.length && !entry.actions.length && Object.keys(entry.hints).length === 0));
        compare(recovered[0].safeBody, "<b>body</b>");
        entries.push(Object.assign({}, entries[159], {
            summary: "excess history"
        }));
        compare(Rules.recover(Rules.checkpoint(entries).text).entries.length, 160);
    }
    function test_recover_rejects_invalid_records_and_versions() {
        for (const text of ["", "{}", '{"version":2,"entries":[]}', '{"version":1,"entries":[{}]}'])
            verify(!!Rules.recover(text).error);
        compare(Rules.recover('{"version":1,"entries":[]}').entries, []);
    }
    function journalEntry() {
        return {
            appName: "app",
            appIcon: "",
            desktopEntry: "",
            summary: "title",
            body: "",
            image: "",
            urgency: 1,
            expireTimeout: 0,
            received: 1,
            count: 1,
            remaining: 0,
            members: [
                {}
            ],
            actions: [
                {
                    identifier: "default"
                }
            ],
            hints: {
                value: 10
            }
        };
    }
    function test_journal_record_budget_precedes_serialization() {
        const entry = journalEntry();
        const entries = Array(Rules.MAX_JOURNAL_RECORDS).fill(entry);
        const allowed = Rules.checkpoint(entries);
        verify(!allowed.error);
        compare(Rules.recover(allowed.text).entries.length, Rules.MAX_JOURNAL_RECORDS);
        // If the rejected path tries to serialize content, this getter throws.
        const unreadable = {
            members: [
                {}
            ]
        };
        Object.defineProperty(unreadable, "body", {
            get: function () {
                throw new Error("must not serialize over-capacity entries");
            }
        });
        entries.push(unreadable);
        verify(!!Rules.checkpoint(entries).error);
        const tooMany = JSON.stringify({
            version: 1,
            entries: Array(Rules.MAX_JOURNAL_RECORDS + 1).fill({})
        });
        verify(Rules.recover(tooMany).error.includes("records"));
    }
    function test_journal_text_budget_exact_boundary_and_authority() {
        const entry = journalEntry();
        const base = Rules.checkpoint([entry]).text;
        // Three-byte UTF-8 characters exercise the conservative byte bound.
        entry.body = "\u0800".repeat(Rules.MAX_JOURNAL_UTF16_CODE_UNITS - base.length);
        const allowed = Rules.checkpoint([entry]);
        verify(!allowed.error);
        compare(allowed.text.length, Rules.MAX_JOURNAL_UTF16_CODE_UNITS);
        const recovered = Rules.recover(allowed.text).entries[0];
        verify(recovered.recoveryPending);
        verify(recovered.key < 0);
        compare(recovered.members, []);
        compare(recovered.actions, []);
        compare(recovered.hints, {});
        entry.body += "x";
        verify(!!Rules.checkpoint([entry]).error);
        verify(!!Rules.recover(allowed.text + " ").error);
    }
    function test_journal_string_preflight_accounts_for_json_escaping() {
        const entry = journalEntry();
        for (const body of ['"\\\n\t\u0001', "\ud800", "\udc00", "\ud800\udc00", "\u0800"]) {
            verify(Rules.journalStringLength(body, 100) >= JSON.stringify(body).length - 2);
            entry.body = body;
            verify(!Rules.checkpoint([entry]).error);
            compare(Rules.recover(Rules.checkpoint([entry]).text).entries[0].body, body);
        }
        entry.body = "\u0001".repeat(Math.floor(Rules.MAX_JOURNAL_UTF16_CODE_UNITS / 6) + 1);
        verify(!!Rules.checkpoint([entry]).error);
    }
}
