pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Shared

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
    TestCase {
        name: "PopupHeader"
        when: windowShown

        function init() {
            failOnWarning(/.*/);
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
