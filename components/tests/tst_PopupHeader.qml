pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Shared
import "../PanelStyle.js" as Style

Item {
    id: fixture
    width: 400
    height: 200

    Component {
        id: headerComponent
        Shared.PopupHeader {
            width: fixture.width
            title: "Tailscale"
            status: "Connected"
        }
    }
    Component {
        id: metricsComponent
        TextMetrics {}
    }
    Component {
        id: legacyComponent
        Item {
            objectName: "legacyHeaderControl"
            implicitWidth: 24
            implicitHeight: 36
            readonly property real inkInsetEnd: 3
        }
    }
    Component {
        id: stateComponent
        Item {
            implicitWidth: 44
            implicitHeight: 44
            readonly property real inkInsetEnd: 6
        }
    }
    Component {
        id: overflowComponent
        Item {
            implicitWidth: 32
            implicitHeight: 32
            readonly property real inkInsetEnd: 14
        }
    }
    TestCase {
        name: "PopupHeader"
        when: windowShown

        function init() {
            failOnWarning(/.*/);
        }
        function test_trailing_slots_reserve_targets_and_align_last_ink_data() {
            const rows = [];
            for (const legacy of [false, true]) {
                for (const state of [false, true]) {
                    for (const overflow of [false, true])
                        rows.push({
                            tag: [legacy, state, overflow].join("-"),
                            legacy,
                            state,
                            overflow
                        });
                }
            }
            return rows;
        }
        function test_trailing_slots_reserve_targets_and_align_last_ink(data) {
            const header = createTemporaryObject(headerComponent, fixture, {
                status: "",
                trailingComponent: data.legacy ? legacyComponent : null,
                stateControlComponent: data.state ? stateComponent : null,
                overflowComponent: data.overflow ? overflowComponent : null
            });
            verify(header !== null);
            const members = [];
            if (data.legacy)
                members.push(findChild(header, "legacyHeaderControl"));
            if (data.state)
                members.push(header.loadedStateControl);
            if (data.overflow)
                members.push(header.loadedOverflow);
            compare(header.loadedStateControl !== null, data.state);
            compare(header.loadedOverflow !== null, data.overflow);
            const last = members.length ? members[members.length - 1] : null;
            compare(header.loadedTrailing, last);
            const inkInset = last ? last.inkInsetEnd : 0;
            const targetWidth = members.reduce((sum, item) => sum + item.width, 0) + Math.max(0, members.length - 1) * Style.compactSpacing;
            compare(header.trailingInkInset, inkInset);
            compare(header.trailingSpace, last ? targetWidth - inkInset + Style.compactSpacing : 0);
            compare(header.titleLabel.width, header.width - header.trailingSpace);
            compare(header.implicitHeight, Math.max(header.titleLabel.height, ...members.map(item => item.height)));
            for (let i = 0; i < members.length; ++i) {
                const start = members[i].mapToItem(header, 0, 0);
                fuzzyCompare(start.y, members[0].mapToItem(header, 0, 0).y, 0.001);
                if (i)
                    fuzzyCompare(start.x - members[i - 1].mapToItem(header, members[i - 1].width, 0).x, Style.compactSpacing, 0.001);
            }
            if (last)
                fuzzyCompare(last.mapToItem(header, last.width - inkInset, 0).x, header.width, 0.001);
        }
        function test_named_slots_can_be_removed_without_stale_reservation() {
            const header = createTemporaryObject(headerComponent, fixture, {
                status: "",
                stateControlComponent: stateComponent,
                overflowComponent: overflowComponent
            });
            verify(header !== null);
            header.overflowComponent = null;
            compare(header.loadedOverflow, null);
            compare(header.loadedTrailing, header.loadedStateControl);
            compare(header.trailingSpace, 44 - 6 + Style.compactSpacing);
            header.stateControlComponent = null;
            compare(header.loadedStateControl, null);
            compare(header.loadedTrailing, null);
            compare(header.trailingSpace, 0);
            compare(header.titleLabel.width, header.width);
            compare(header.implicitHeight, header.titleLabel.height);
        }
        function test_inline_fit_includes_both_status_paddings_data() {
            return [{tag: "default", left: 0, right: 0},
                    {tag: "leading", left: 9, right: 0},
                    {tag: "trailing", left: 0, right: 9},
                    {tag: "both", left: 9, right: 7}];
        }
        function test_inline_fit_includes_both_status_paddings(data) {
            const header = createTemporaryObject(headerComponent, fixture);
            verify(header !== null);
            header.subtitleLabel.leftPadding = data.left;
            header.subtitleLabel.rightPadding = data.right;
            const title = createTemporaryObject(metricsComponent, fixture, {font: header.titleLabel.font, text: header.title});
            const status = createTemporaryObject(metricsComponent, fixture, {font: header.subtitleLabel.font, text: header.status});
            const fitWidth = Math.ceil(title.advanceWidth) + header.subtitleSpacing + Math.ceil(status.advanceWidth) + data.left + data.right;
            header.width = fitWidth;
            verify(waitForRendering(header));
            verify(header.statusInline);
            compare(header.subtitleLabel.x, header.titleLabel.width + header.subtitleSpacing);
            verify(header.subtitleLabel.contentWidth <= header.subtitleLabel.width - data.left - data.right);
            header.width = fitWidth - 1;
            verify(waitForRendering(header));
            verify(!header.statusInline);
            compare(header.subtitleLabel.x, 0);
            compare(header.subtitleLabel.y, header.titleLabel.height + header.subtitleSpacing);
            verify(header.subtitleLabel.contentWidth <= header.subtitleLabel.width - data.left - data.right);
        }
    }
}
