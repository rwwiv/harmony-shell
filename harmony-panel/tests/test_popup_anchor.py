"""Check virtual-root imports and reloads without mapping windows or grabbing input."""

import json
import os
import re
import subprocess
import tempfile
import time
import unittest
from pathlib import Path


# Native bar contract (DESIGN_LANGUAGE protected Bar; TRAY-BARTENDER section 7).
BAR_HEIGHT = 38
BAR_CONTENT_HEIGHT = 28
FIXED_MODULE_WIDTH = 204
EDGE_INSET = 12


def style_number(name):
    source = (Path(__file__).parents[2] / "components/PanelStyle.js").read_text()
    return float(re.search(rf"^var {name} = ([0-9.]+);", source, re.MULTILINE)[1])


# BarIconSlot reserves canvas plus optical padding on both sides. TrayIcon's
# 16px canvas has a 15px optical envelope; TrayItemIcon reserves 12px.
ICON_GAP = style_number("barIconGap")
CORNER_GAP = style_number("barCornerGap")
EXPANDER_WIDTH = 16 + ICON_GAP - 1
APP_WIDTH = 12 + ICON_GAP
DRAWER_WIDTH = 2 * APP_WIDTH
RIGHT_INSET = max(8, EDGE_INSET - 4, 12 + 4 + CORNER_GAP - ICON_GAP / 2)
WORKSPACE_BACKGROUND_X = EDGE_INSET + 4 + CORNER_GAP - 8


class PopupAnchorTests(unittest.TestCase):
    def test_popup_follows_trigger_edge_and_stays_above_panel(self):
        display = os.environ.get("WAYLAND_DISPLAY")
        runtime_dir = os.environ.get("XDG_RUNTIME_DIR")
        if not display or not runtime_dir:
            self.skipTest("Hidden layer geometry check requires a Wayland connection")
        wayland_display = str(Path(runtime_dir) / display)
        source = """
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "." as Panel
import "components/PanelStyle.js" as Style

Scope {
    id: root
    property int step: 0
    property var checks: ({})
    readonly property int expectedBarHeight: 38
    readonly property real expectedExpanderWidth: 16 + Style.barIconGap - 1
    readonly property real expectedAppWidth: 12 + Style.barIconGap
    property var firstHost: null
    property var secondHost: null
    property real collapsedHeight: 0
    property real nativeHeight: 0
    property real nativeWidth: 0
    property real topNativeHeight: 0
    property bool stableGeometry: true
    property bool frameGeometry: true
    property bool barGeometryDone: false
    property int barPhase: 0
    property int barTicks: 0
    property var barSamples: []
    property var inlineTray: findNamed(trayHost.bar.contentItem, "fixtureTray")
    property var trayBar: trayHost.bar
    QtObject {
        id: fakeServices
        readonly property var provider: fakeProvider
        readonly property var clock: fakeClock
        readonly property var recordingState: fakeRecording
        readonly property var dndState: fakeDnd
        readonly property var idleState: fakeIdle
        readonly property var settings: fakeSettings
        property bool primaryPanel: false
        readonly property var monitors: Quickshell.screens.map((screen, index) => ({
            id: index, name: screen.name, activeWorkspace: {id: index + 1}
        }))
        readonly property var workspaces: monitors.map(monitor => ({
            id: monitor.id + 1, name: String(monitor.id + 1), monitor: monitor,
            toplevels: {values: [{}]}, urgent: false
        }))
    }
    QtObject {
        id: fakeDnd
        property var enabled: null
    }
    QtObject {
        id: fakeIdle
        property var enabled: null
    }
    QtObject {
        id: fakeSettings
        property var snapshot: ({panel: {edgeInset: 12}})
    }
    QtObject {
        id: fakeClock
        property date date: new Date(2026, 8, 29, 23, 59)
    }
    QtObject {
        id: fakeRecording
        property var active: false
        readonly property bool indicatorVisible: active === true
        property string errorText: ""
        function stop() {}
    }
    QtObject {
        id: fakeProvider
        property int revision: 1
    }
    Panel.PopupCoordinator { id: globalCoordinator }
    // Instantiate the real menu adapter with no remote handle: this exercises
    // QsMenuOpener/recursive component imports without initializing SystemTray.
    Panel.TrayMenuSource { id: traySource }
    QtObject {
        id: trayApp
        property string id: "hidden-fake"
        property string title: "Hidden fake"
        property string icon: ""
        property int status: 0
        property int activations: 0
        function activate() { activations++; }
    }
    Component {
        id: inlineFixture
        Row {
            Panel.TrayButton {
                objectName: "fixtureTray"
                items: [trayApp, trayApp]
                animationsEnabled: false
                menuSourceComponent: Component { Panel.TrayMenuSource {} }
            }
            Item { width: 100; height: 28 }
        }
    }
    Panel.PanelInstance {
        id: trayHost
        services: fakeServices
        coordinator: globalCoordinator
        screen: Quickshell.screens[0]
        presentationVisible: false
        contentComponent: inlineFixture
    }
    Panel.PanelPopover {
        id: inlineContext
        panelWindow: trayBar
        placement: "top"
        contentComponent: inlineTray.menuComponent
    }
    Component {
        id: trayContent
        Panel.TrayMenu {}
    }
    Panel.PanelPopover {
        id: trayPopup
        panelWindow: bar
        contentComponent: trayContent
    }
    Component {
        id: emptyBar
        Row {
            Panel.TrayButton {
                objectName: "animatedTray"
                items: [trayApp, trayApp]
                menuSourceComponent: Component { Panel.TrayMenuSource {} }
            }
            Item { objectName: "fixedModule"; width: 204; height: 28 }
        }
    }
    Component {
        id: hostFactory
        Panel.PanelInstance {
            services: fakeServices
            coordinator: globalCoordinator
            screen: Quickshell.screens[0]
            presentationVisible: false
            contentComponent: emptyBar
        }
    }
    Component {
        id: overflowingGroup
        Item { implicitWidth: 10000; implicitHeight: 28 }
    }
    Variants {
        id: panels
        model: Quickshell.screens
        delegate: Panel.PanelInstance {
            required property var modelData
            screen: modelData
            services: fakeServices
            coordinator: globalCoordinator
            presentationVisible: false
            contentComponent: emptyBar
        }
    }
    function menu(item) {
        if (item.objectName === "audioMenu") return item;
        for (const child of item.children) {
            const found = menu(child);
            if (found) return found;
        }
        return null;
    }
    function findNamed(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children) {
            const found = findNamed(child, name);
            if (found) return found;
        }
        return null;
    }
    function settled(item) {
        if (item.animating === true) return false;
        return item.children.every(child => settled(child));
    }
    function layoutHidden(item) {
        // Unmapped windows do not get the usual render-driven positioner polish.
        for (const child of item.children) layoutHidden(child);
        if (typeof item.forceLayout === "function") item.forceLayout();
    }
    function expectedRightInset(inset) {
        // Both injected Rows lack cornerPadding, so the optical half-gap applies.
        return Math.max(8, inset - 4, Math.max(12, (inset - 4) / 2) + 4 + Style.barCornerGap - Style.barIconGap / 2);
    }
    function expectedCornerMargin(inset) {
        return Math.max(2, Math.min(Math.max(12, (inset - 4) / 2) + 2 - 7, expectedRightInset(inset) - 14));
    }
    PanelWindow {
        id: bar
        visible: false
        implicitWidth: 1200
        implicitHeight: 36
        anchors { bottom: true; right: true }
        margins { bottom: 12; right: 12 }
        exclusiveZone: 0
        Item {
            x: 900
            y: 4
            Panel.AudioButtonView {
                id: trigger
                x: 36
                muted: true
                property Component menuComponent: audioContent
            }
            // Exercise ModuleButton's shared slot through the virtual-root link too.
            Panel.BatteryButton { x: 100; snapshot: ({ready: true, present: true, percentage: 1}) }
        }
    }
    Component {
        id: audioContent
        Panel.AudioMenu {
            objectName: "audioMenu"
            available: true
            devices: [{id: 1, name: "One", selected: true}, {id: 2, name: "Two", selected: false}]
        }
    }
    Component {
        id: batteryContent
        Panel.BatteryMenu { lines: ["50% · Charging"]; profiles: ["balanced"] }
    }
    Component {
        id: networkContent
        Panel.NetworkMenu { networkState: ({title: "Network", status: "Disconnected"}) }
    }
    Component {
        id: overflowContent
        Panel.NetworkMenu { errorText: Array(100).fill("Long error details that must remain accessible").join("\\n") }
    }
    Panel.PanelPopover {
        id: popup
        panelWindow: bar
        triggerItem: trigger
        contentComponent: audioContent
    }
    Panel.PanelPopover {
        id: topPopup
        panelWindow: bar
        placement: "top"
        contentComponent: popup.contentComponent
    }
    Panel.PanelPopover {
        id: calendarPopup
        panelWindow: bar
        placement: "top"
        contentComponent: Panel.CalendarMenu { now: fakeClock.date }
    }
    Panel.PanelPopover {
        id: maskPopup
        panelWindow: bar
        contentComponent: Item {
            implicitHeight: 100
            property Item dropdownSurface: Rectangle {
                parent: maskPopup.contentItem
                x: 16; y: 300; width: 328; height: 124
            }
        }
    }
    FileView {
        id: output
        path: Quickshell.env("TEST_OUTPUT")
        preload: false
    }
    Timer {
        interval: 16
        running: true
        repeat: true
        onTriggered: {
            for (const host of panels.instances) {
                root.layoutHidden(host.bar.contentItem);
                const tray = root.findNamed(host.bar.contentItem, "animatedTray");
                const fixed = root.findNamed(host.bar.contentItem, "fixedModule");
                const app = root.findNamed(tray, "trayApp-1");
                host.selectedControl = tray;
                tray.menuTrigger = app;
                const frame = host.bar.mask.item;
                const clock = root.findNamed(host.bar.contentItem, "panelClock");
                const left = root.findNamed(host.bar.contentItem, "panelLeftContent");
                const row = root.findNamed(left.item, "workspaceButtons");
                const workspace = row.children.find(child => child.objectName.startsWith("workspace-"));
                const label = root.findNamed(workspace, "workspaceShadow").source;
                host.selectedControl = clock;
                host.popup.updatePosition();
                const calendarRight = host.popup.margins.right + host.popup.shadowPadding;
                const calendarAlignment = host.popup.horizontalAlignment;
                const calendarWidth = host.popup.mask.item.width;
                host.selectedControl = tray;
                host.popup.updatePosition();
                root.barSamples.push({
                    calendarRight: calendarRight,
                    calendarAlignment: calendarAlignment,
                    calendarWidth: calendarWidth,
                    trayAlignment: host.popup.horizontalAlignment,
                    clockCenter: clock.x + clock.width / 2,
                    clockVisible: clock.visible,
                    clockFits: clock.x >= left.x + left.width + 8
                        && clock.x + clock.width + 8 <= tray.mapToItem(host.bar.contentItem, 0, 0).x,
                    workspaceBackgroundX: workspace.background.mapToItem(host.bar.contentItem, 0, 0).x,
                    workspaceLabelX: label.mapToItem(host.bar.contentItem, 0, 0).x,
                    phase: root.barPhase, screen: host.screen.name,
                    screenWidth: host.screen.width, hostWidth: host.bar.width,
                    implicitWidth: host.bar.implicitWidth, hostHeight: host.bar.height,
                    frameX: frame.x, frameWidth: frame.width, frameHeight: frame.height,
                    drawerWidth: tray.drawerWidth,
                    fixedX: fixed.mapToItem(host.bar.contentItem, 0, 0).x,
                    expanderX: tray.expander.mapToItem(host.bar.contentItem, 0, 0).x,
                    appRight: app.mapToItem(host.bar.contentItem, app.width, 0).x,
                    popupRight: host.popup.margins.right + host.popup.shadowPadding,
                    hidden: !host.bar.visible && !host.popup.visible,
                    transparent: host.bar.color.a === 0,
                    frameAlpha: frame.color.a,
                    contentY: tray.mapToItem(host.bar.contentItem, 0, 0).y
                });
            }
            root.barTicks++;
            // Full reveal/collapse, then reverse a partial reveal without a snap.
            if (root.barPhase === 0 || root.barTicks >= (root.barPhase === 3 ? 4 : 20)) {
                root.barPhase++;
                root.barTicks = 0;
                for (const host of panels.instances)
                    root.findNamed(host.bar.contentItem, "animatedTray").expanded = root.barPhase === 1 || root.barPhase === 3;
            }
            if (root.barPhase === 5) {
                root.barGeometryDone = true;
                running = false;
            }
        }
    }
    Timer {
        interval: 80
        running: true
        repeat: true
        onTriggered: {
            root.layoutHidden(popup.contentItem);
            root.layoutHidden(topPopup.contentItem);
            root.layoutHidden(calendarPopup.contentItem);
            root.layoutHidden(trayBar.contentItem);
            if (root.step > 0) {
                root.stableGeometry = root.stableGeometry
                    && popup.height === root.nativeHeight && popup.implicitHeight === root.nativeHeight
                    && popup.width === root.nativeWidth
                    && topPopup.height === root.topNativeHeight && topPopup.implicitHeight === root.topNativeHeight
                    && topPopup.width === root.nativeWidth;
                for (const surface of [popup, topPopup]) {
                    const frame = surface.mask.item;
                    root.frameGeometry = root.frameGeometry && frame !== null
                        && frame.width === 360 && frame.x === 8 && surface.width === 376
                        && frame.height === Math.min(surface.height - 16, frame.implicitHeight)
                        && frame.y === (surface.placement === "top" ? 8 : surface.height - frame.height - 8);
                }
            }
            // Wait on animation state, not an 80ms sample of a 140ms reveal.
            if (!root.settled(popup.contentItem)) return;
            popup.updatePosition();
            if (root.step === 0) {
                root.firstHost = hostFactory.createObject(root);
                root.secondHost = hostFactory.createObject(root);
                const recordingClock = root.findNamed(root.firstHost.bar.contentItem, "panelClock");
                const recordingButton = root.findNamed(root.firstHost.bar.contentItem, "panelRecording");
                const corner = root.findNamed(root.firstHost.bar.contentItem, "panelCornerIndicators");
                root.checks.recordingInactiveHidden = !recordingButton.visible;
                fakeRecording.active = true;
                const recordingGroup = root.findNamed(root.firstHost.bar.contentItem, "panelRightContent");
                root.checks.recordingAtRightCorner = recordingButton.visible
                    && corner.x + corner.width === root.firstHost.bar.width - root.expectedCornerMargin(root.firstHost.edgeInset)
                    && recordingGroup.x + recordingGroup.width === root.firstHost.bar.width - root.expectedRightInset(root.firstHost.edgeInset)
                    && recordingClock.x + recordingClock.width / 2 === root.firstHost.bar.width / 2;
                root.checks.cornerCombinations = true;
                for (const inset of [0, 12, 64, 256]) {
                    fakeSettings.snapshot = {panel: {edgeInset: inset}};
                    for (let mask = 0; mask < 8; mask++) {
                        fakeRecording.active = !!(mask & 1);
                        fakeDnd.enabled = !!(mask & 2);
                        fakeIdle.enabled = !!(mask & 4);
                        for (const host of [root.firstHost, root.secondHost]) {
                            const stack = root.findNamed(host.bar.contentItem, "panelCornerIndicators");
                            const group = root.findNamed(host.bar.contentItem, "panelRightContent");
                            const clock = root.findNamed(host.bar.contentItem, "panelClock");
                            const count = Number(fakeRecording.active) + Number(fakeDnd.enabled) + Number(fakeIdle.enabled);
                            root.checks.cornerCombinations = root.checks.cornerCombinations
                                && stack.count === count
                                && stack.width === 14 && stack.height === (count ? 14 : 0)
                                && stack.x + stack.width === host.bar.width - root.expectedCornerMargin(inset)
                                && stack.y === (root.expectedBarHeight - stack.height) / 2
                                && stack.x >= 0 && stack.x + stack.width <= host.bar.width
                                && stack.y >= 0 && stack.y + stack.height <= root.expectedBarHeight
                                && group.x + group.width === host.bar.width - root.expectedRightInset(inset)
                                && clock.x + clock.width / 2 === host.bar.width / 2
                                && host.bar.width === host.screen.width && host.bar.height === root.expectedBarHeight;
                        }
                    }
                }
                fakeSettings.snapshot = {panel: {edgeInset: 12}};
                fakeDnd.enabled = fakeIdle.enabled = null;
                fakeServices.primaryPanel = true;
                root.checks.primaryReservation = root.firstHost.bar.exclusiveZone === root.expectedBarHeight
                    && root.firstHost.bar.implicitHeight === root.expectedBarHeight
                    && root.firstHost.barHeight === root.expectedBarHeight
                    && root.firstHost.bar.mask.item.height === root.expectedBarHeight
                    && root.firstHost.popup.panelHeight === root.expectedBarHeight;
                fakeServices.primaryPanel = false;
                fakeRecording.active = false;
                root.checks.recordingSpaceReleased = !recordingButton.visible
                    && recordingGroup.x + recordingGroup.width === root.firstHost.bar.width - root.expectedRightInset(root.firstHost.edgeInset);
                root.checks.sharedIdentity = root.firstHost.services === root.secondHost.services
                    && root.firstHost.services.provider === fakeProvider;
                root.checks.localWindows = root.firstHost.bar !== root.secondHost.bar
                    && root.firstHost.popup !== root.secondHost.popup;
                root.checks.registeredBars = globalCoordinator.bars.length === Quickshell.screens.length + 3
                    && globalCoordinator.bars.includes(root.firstHost.bar)
                    && globalCoordinator.bars.includes(root.secondHost.bar);
                fakeProvider.revision = 2;
                root.checks.sharedUpdate = root.firstHost.services.provider.revision === 2
                    && root.secondHost.services.provider.revision === 2;
                fakeClock.date = new Date(2026, 8, 30, 0, 0);
                root.checks.clockMidnightShared = root.findNamed(root.firstHost.bar.contentItem, "panelClock").timeText === "12:00 AM"
                    && root.findNamed(root.secondHost.bar.contentItem, "panelClock").timeText === "12:00 AM";
                root.firstHost.contentComponent = overflowingGroup;
                root.secondHost.leftContentComponent = overflowingGroup;
                root.checks.calendarNativeHeight = calendarPopup.height;
                root.checks.calendarFrameHeight = calendarPopup.mask.item.height;
                calendarPopup.menu.select(new Date(2024, 1, 29), false);
                // Exercise destruction cleanup without ever opening/grabbing a window.
                globalCoordinator.owner = root.firstHost;
                globalCoordinator.current = trigger;
                globalCoordinator.activeKind = "battery";
                root.checks.hiddenOwnerInactive = !globalCoordinator.visible;
                root.checks.trayAdapterEmpty = traySource.entries.length === 0
                    && traySource.depth === 0 && traySource.heading === "";
                root.checks.trayHostHidden = !trayPopup.visible
                    && trayPopup.loadedContent.width === 328
                    && trayPopup.menu.entries.length === 0
                    && trayPopup.menu.menuSource === null;
                root.checks.inlineColdClosed = !inlineTray.expanded
                    && inlineTray.width === root.expectedExpanderWidth && trayBar.mask.item.width === trayBar.screen.width
                    && trayBar.width === trayBar.screen.width
                    && inlineContext.menu.menuSource === null;
                inlineTray.expanded = true;
                root.checks.firstRightMargin = popup.margins.right + popup.shadowPadding;
                root.checks.firstTriggerRight = trigger.mapToItem(bar.contentItem, trigger.width, 0).x;
                root.checks.triggerEnvelope = trigger.layoutBounds.width === 22 && trigger.width === 18 + Style.barIconGap;
                root.checks.screenWidth = popup.screen.width;
                root.checks.popupWidth = popup.mask.item.width;
                root.checks.contentWidth = popup.loadedContent.width;
                root.checks.padding = popup.contentPadding;
                root.checks.bottomMargin = popup.margins.bottom + popup.shadowPadding;
                root.checks.bottomRightAnchored = popup.anchors.bottom && popup.anchors.right;
                root.checks.collapsed = !root.menu(popup.contentItem).devicesExpanded;
                root.collapsedHeight = popup.mask.item.height;
                root.nativeHeight = popup.height;
                root.nativeWidth = popup.width;
                root.topNativeHeight = topPopup.height;
                trigger.x = 0;
                root.menu(popup.contentItem).devicesExpanded = true;
            } else if (root.step === 1) {
                const crowdedClock = root.findNamed(root.firstHost.bar.contentItem, "panelClock");
                root.checks.clockCrowdingHidesWithoutMoving = !crowdedClock.visible
                    && crowdedClock.x + crowdedClock.width / 2 === root.firstHost.bar.width / 2
                    && root.firstHost.bar.width === root.firstHost.screen.width;
                const leftCrowdedClock = root.findNamed(root.secondHost.bar.contentItem, "panelClock");
                root.checks.clockLeftCrowdingHidesWithoutMoving = !leftCrowdedClock.visible
                    && leftCrowdedClock.x + leftCrowdedClock.width / 2 === root.secondHost.bar.width / 2
                    && root.secondHost.bar.width === root.secondHost.screen.width;
                root.secondHost.leftContentComponent = null;
                root.checks.calendarStableFebruary = calendarPopup.height === root.checks.calendarNativeHeight
                    && calendarPopup.mask.item.height === root.checks.calendarFrameHeight;
                calendarPopup.menu.select(new Date(2024, 8, 1), false);
                const apps = [root.findNamed(inlineTray, "trayApp-0"), root.findNamed(inlineTray, "trayApp-1")];
                root.checks.inlineExpanded = inlineTray.width === root.expectedExpanderWidth + 2 * root.expectedAppWidth
                    && trayBar.mask.item.width === trayBar.screen.width && apps.length === 2
                    && trayBar.width === trayBar.screen.width
                    && apps[0].width === root.expectedAppWidth && apps[1].width === root.expectedAppWidth
                    && inlineTray.expander.x === 0;
                inlineContext.triggerItem = apps[0];
                inlineContext.updatePosition();
                root.checks.inlineFirstAnchor = inlineContext.margins.right + inlineContext.shadowPadding === Math.max(8, Math.min(Math.max(8, trayBar.screen.width - 368), root.expectedRightInset(12) + 100 + root.expectedAppWidth));
                inlineContext.triggerItem = apps[1];
                inlineContext.updatePosition();
                root.checks.inlineSecondAnchor = inlineContext.margins.right + inlineContext.shadowPadding === Math.max(8, Math.min(Math.max(8, trayBar.screen.width - 368), root.expectedRightInset(12) + 100));
                inlineTray.expanded = false;
                root.checks.dropdownKeepsFrameHeight = popup.mask.item.height === root.collapsedHeight;
                // Qt does not open an item popup while its native host is hidden.
                // Verify the production mask union with a synthetic item instead.
                root.checks.dropdownSurfaceMasked = maskPopup.mask.regions.length === 3
                    && maskPopup.mask.regions[0].item === maskPopup.menu.dropdownSurface
                    && maskPopup.mask.regions[0].item.width === 328
                    && maskPopup.mask.regions[0].item.height === 124
                    && maskPopup.mask.regions[1].item === null
                    && maskPopup.mask.regions[2].intersection === Intersection.Intersect
                    && maskPopup.mask.regions[2].width === 0
                    && maskPopup.mask.regions[2].height === 0;
                root.checks.opaqueContent = popup.loadedContent.opacity === 1 && popup.loadedContent.scale === 1;
                root.firstHost.destroy();
                root.checks.secondRightMargin = popup.margins.right + popup.shadowPadding;
                root.checks.secondTriggerRight = trigger.mapToItem(bar.contentItem, trigger.width, 0).x;
                popup.resetContent();
                root.checks.resetCollapsed = !root.menu(popup.contentItem).devicesExpanded;
                popup.contentComponent = batteryContent;
            } else if (root.step === 2) {
                const emptyLeftClock = root.findNamed(root.secondHost.bar.contentItem, "panelClock");
                root.checks.emptyLeftDoesNotHideClock = emptyLeftClock.visible
                    && emptyLeftClock.x + emptyLeftClock.width / 2 === root.secondHost.bar.width / 2;
                root.checks.calendarStableSeptember = calendarPopup.height === root.checks.calendarNativeHeight
                    && calendarPopup.mask.item.height === root.checks.calendarFrameHeight
                    && !calendarPopup.visible;
                delete root.checks.calendarNativeHeight;
                delete root.checks.calendarFrameHeight;
                root.checks.inlineCollapsed = inlineTray.width === root.expectedExpanderWidth
                    && trayBar.mask.item.width === trayBar.screen.width && trayApp.activations === 0
                    && trayBar.width === trayBar.screen.width
                    && !trayBar.visible && !inlineContext.visible
                    && inlineContext.menu.menuSource === null;
                root.checks.destroyedOwnerCleared = globalCoordinator.owner === null
                    && globalCoordinator.current === null && globalCoordinator.activeKind === "";
                globalCoordinator.owner = root.secondHost;
                globalCoordinator.current = trigger;
                globalCoordinator.activeKind = "battery";
                root.checks.batteryMenu = popup.menu.presentation.title === "50%"
                    && popup.loadedContent.width === 328;
                popup.menu.profilesExpanded = true;
                // Native item popups cannot open in this unmapped host (as above).
                // Non-vacuous open/reset coverage lives in tst_ThemeSettings.qml.
                popup.resetContent();
                root.checks.batteryReset = !popup.menu.profilesExpanded;
                popup.contentComponent = networkContent;
            } else if (root.step === 3) {
                root.secondHost.destroy();
                root.checks.networkMenu = popup.menu.networkState.title === "Network"
                    && popup.loadedContent.width === 328;
                popup.menu.actions.page = "nearby";
                popup.menu.actions.pickerMode = true;
                popup.resetContent();
                root.checks.networkReset = popup.menu.actions.page === "overview"
                    && !popup.menu.actions.pickerMode;
                popup.contentComponent = audioContent;
            } else if (root.step === 4) {
                root.checks.lastOwnerCleared = globalCoordinator.owner === null
                    && globalCoordinator.current === null && globalCoordinator.activeKind === "";
                root.checks.audioRestored = !root.menu(popup.contentItem).devicesExpanded;
                root.checks.collapsedFrameRestored = popup.mask.item.height === root.collapsedHeight;
                popup.contentComponent = overflowContent;
            } else {
                if (!root.barGeometryDone) return;
                root.checks.barSamples = root.barSamples;
                root.checks.heightBounded = popup.implicitHeight <= popup.screen.height - 52;
                root.checks.stableNativeDimensions = root.stableGeometry;
                root.checks.frameAndMaskFollowContent = root.frameGeometry;
                root.checks.topHostBounded = topPopup.implicitHeight === topPopup.screen.height - 40
                    && topPopup.margins.top === 40 && topPopup.margins.bottom === 0;
                topPopup.reservedHeight = 18;
                root.checks.partialReservation = topPopup.margins.top === 22
                    && topPopup.implicitHeight === topPopup.screen.height - 40;
                topPopup.reservedHeight = 36;
                root.checks.fullReservation = topPopup.margins.top === 4
                    && topPopup.implicitHeight === topPopup.screen.height - 40;
                root.checks.bottomHostInsets = popup.margins.top === 0 && popup.margins.bottom === 52;
                root.checks.contentOverflows = popup.loadedContent.implicitHeight > popup.implicitHeight;
                // Loader sits inside Flickable's contentItem.
                const viewport = popup.loadedContent.parent.parent.parent;
                root.checks.clipped = viewport.clip && viewport.contentHeight > viewport.height;
                viewport.contentY = 100;
                popup.resetContent();
                root.checks.scrollReset = viewport.contentY === 0;
                root.checks.hidden = !popup.visible && !bar.visible;
                root.checks.screenCount = Quickshell.screens.length;
                root.checks.hostCount = panels.instances.length;
                root.checks.screenHosts = panels.instances.every(host =>
                    Quickshell.screens.includes(host.screen)
                    && host.bar.screen === host.screen && host.popup.screen === host.screen
                    && !host.bar.visible && !host.popup.visible
                    && host.bar.implicitWidth === host.screen.width && host.bar.width === host.screen.width
                    && host.bar.mask.item.width === host.screen.width && host.bar.implicitHeight === root.expectedBarHeight
                    && host.bar.margins.right === 0 && host.bar.margins.top === 0
                    && host.bar.margins.left === 0
                    && host.bar.anchors.top && host.bar.anchors.left && host.bar.anchors.right && !host.bar.anchors.bottom
                    && host.bar.WlrLayershell.layer === (host.osdFullscreen ? WlrLayer.Bottom : WlrLayer.Top)
                    && host.bar.exclusionMode === ExclusionMode.Normal
                    && host.bar.exclusiveZone === 0 && host.services === fakeServices
                    && host.popup.placement === "top" && host.popup.anchors.top && host.popup.anchors.bottom
                    && host.popup.exclusionMode === ExclusionMode.Normal
                    && host.popup.margins.top === root.expectedBarHeight + Style.spacing - Style.popupShadowPadding);
                root.checks.uniqueScreens = Quickshell.screens.every(screen =>
                    panels.instances.filter(host => host.screen === screen).length === 1);
                root.checks.retiredBarsRemoved = globalCoordinator.bars.length === Quickshell.screens.length + 1
                    && panels.instances.every(host => globalCoordinator.bars.includes(host.bar));
                root.checks.generation = @GENERATION@;
                running = false;
                output.setText(JSON.stringify(root.checks));
            }
            root.step++;
        }
    }
}
"""
        with tempfile.TemporaryDirectory(
            prefix="a", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory) / "panel"
            root.mkdir()
            # Keep the private runtime short enough for Hyprland's Unix socket.
            runtime = Path(directory)
            (runtime / "hypr").symlink_to(Path(runtime_dir) / "hypr")
            output = root / "result.json"
            output.write_text("{}")
            panel = Path(__file__).parents[1]
            # Preserve the real sibling layout too: old ../components imports
            # exist physically, but qs must reject them outside its virtual root.
            (root.parent / "components").symlink_to(
                panel.parent / "components", target_is_directory=True
            )
            # Keep production sources behind qs's virtual root, including the
            # consumer-local directory link. Never load the real shell/services.
            for path in panel.iterdir():
                if path.suffix in {".qml", ".js"} and path.name != "shell.qml":
                    (root / path.name).symlink_to(path)
            (root / "components").symlink_to(
                panel / "components", target_is_directory=True
            )
            (root / "assets").symlink_to(panel / "assets", target_is_directory=True)
            entrypoint = root / "shell.qml"
            entrypoint.write_text(source.replace("@GENERATION@", "1"))
            process = subprocess.Popen(
                ["quickshell", "--path", str(root)],
                env=os.environ
                | {
                    "QT_QPA_PLATFORM": "wayland",
                    "QT_QUICK_BACKEND": "software",
                    "WAYLAND_DISPLAY": wayland_display,
                    "XDG_RUNTIME_DIR": str(runtime),
                    "XDG_CACHE_HOME": str(root / "cache"),
                    "XDG_STATE_HOME": str(root / "state"),
                    "TEST_OUTPUT": str(output),
                    "HARMONY_NATIVE_WIRELESS_CONTROLS": "1",
                    "HARMONY_PANEL_PRIMARY": "0",
                    "HARMONY_CALENDAR_EVENTS": "1",
                    "HARMONY_RESIZE_PROBE_HIDDEN": "0",
                },
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
            )
            try:
                for generation in (1, 2):
                    if generation == 2:
                        # Only this private entrypoint changes: qs's file watcher
                        # must rebuild the symlink-backed virtual configuration.
                        entrypoint.write_text(source.replace("@GENERATION@", "2"))
                    deadline = time.monotonic() + 8
                    while time.monotonic() < deadline:
                        try:
                            checks = json.loads(output.read_text())
                        except json.JSONDecodeError:
                            checks = {}
                        if checks.get("generation") == generation:
                            break
                        if process.poll() is not None:
                            break
                        time.sleep(0.05)
                    else:
                        self.fail(
                            f"No hidden geometry result for generation {generation}"
                        )
                    self.assertEqual(checks.pop("generation", None), generation)
                    self.check_geometry(checks)
            finally:
                process.terminate()
                try:
                    logs, _ = process.communicate(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    logs, _ = process.communicate(timeout=3)
                print(logs)
            self.assertNotIn("ERROR", logs)
            self.assertNotIn("quickshell.qmlscanner", logs)
            self.assertNotIn("WARN", logs)
            self.assertIn("Reloading configuration", logs)

    def check_geometry(self, checks):
        samples = checks.pop("barSamples")
        for sample in samples:
            with self.subTest(sample=sample):
                width = sample["screenWidth"]
                self.assertEqual(sample["hostWidth"], width)
                self.assertEqual(sample["implicitWidth"], width)
                self.assertEqual(sample["hostHeight"], BAR_HEIGHT)
                self.assertEqual(sample["frameHeight"], BAR_HEIGHT)
                self.assertEqual(sample["frameWidth"], width)
                self.assertEqual(sample["frameX"], 0)
                self.assertAlmostEqual(sample["clockCenter"], width / 2)
                self.assertEqual(sample["workspaceBackgroundX"], WORKSPACE_BACKGROUND_X)
                self.assertAlmostEqual(
                    sample["workspaceLabelX"], WORKSPACE_BACKGROUND_X + 8, delta=1
                )
                self.assertEqual(sample["calendarAlignment"], "center")
                self.assertEqual(sample["trayAlignment"], "right")
                self.assertEqual(sample["calendarWidth"], 360)
                self.assertEqual(sample["calendarRight"], max(8, (width - 360) / 2))
                if width >= 376:
                    self.assertEqual(
                        width - sample["calendarRight"] - sample["calendarWidth"] / 2,
                        width / 2,
                    )
                self.assertEqual(sample["clockVisible"], sample["clockFits"])
                fixed_x = width - RIGHT_INSET - FIXED_MODULE_WIDTH
                self.assertAlmostEqual(sample["fixedX"], fixed_x)
                self.assertAlmostEqual(
                    sample["expanderX"], fixed_x - EXPANDER_WIDTH - sample["drawerWidth"]
                )
                self.assertAlmostEqual(sample["appRight"], fixed_x)
                self.assertEqual(
                    sample["popupRight"],
                    max(8, min(max(8, width - 368), RIGHT_INSET + FIXED_MODULE_WIDTH)),
                )
                self.assertEqual(
                    sample["contentY"], (BAR_HEIGHT - BAR_CONTENT_HEIGHT) / 2
                )
                self.assertTrue(sample["hidden"])
                self.assertTrue(sample["transparent"])
                self.assertAlmostEqual(sample["frameAlpha"], 0.5, places=2)
        for screen in {sample["screen"] for sample in samples}:
            for phase in range(5):
                widths = [
                    sample["drawerWidth"]
                    for sample in samples
                    if sample["screen"] == screen and sample["phase"] == phase
                ]
                self.assertTrue(widths, (screen, phase))
                self.assertTrue(
                    all(0 <= width <= DRAWER_WIDTH for width in widths), widths
                )
                if phase == 0:
                    self.assertEqual(widths, [0])
                else:
                    self.assertTrue(any(0 < width < DRAWER_WIDTH for width in widths), widths)
                    if phase != 3:
                        self.assertEqual(widths[-1], DRAWER_WIDTH if phase == 1 else 0)
                    self.assertEqual(widths, sorted(widths, reverse=phase in (2, 4)))
            screen_samples = [
                sample for sample in samples if sample["screen"] == screen
            ]
            print(
                f"Stable bar {screen}: {len(screen_samples)} samples; "
                f"host/background/mask {screen_samples[0]['hostWidth']}x{BAR_HEIGHT}; drawer 0..{DRAWER_WIDTH:g}; "
                f"fixed module x={screen_samples[0]['fixedX']}; "
                f"tray app right={screen_samples[0]['appRight']}; popup right={screen_samples[0]['popupRight']}"
            )
        screen_count = checks.pop("screenCount")
        host_count = checks.pop("hostCount")
        self.assertGreater(screen_count, 0)
        self.assertEqual(host_count, screen_count)
        print(
            f"Hidden Variants: {host_count} hosts / {screen_count} screens; "
            "two-host shared injection and destruction checked"
        )
        screen_width = checks.pop("screenWidth")
        self.assertEqual(checks.pop("popupWidth"), 360)
        self.assertEqual(checks.pop("contentWidth"), 328)
        self.assertEqual(checks.pop("padding"), 16)
        # Desired margin = bar right margin + bar width - trigger right.
        # A wider popup clamps at the screen's left inset on small screens.
        max_right = max(8, screen_width - 360 - 8)
        first_right = checks.pop("firstTriggerRight")
        second_right = checks.pop("secondTriggerRight")
        self.assertEqual(first_right - second_right, 36)
        self.assertEqual(
            checks.pop("firstRightMargin"),
            max(8, min(max_right, 12 + 1200 - first_right)),
        )
        self.assertEqual(
            checks.pop("secondRightMargin"),
            max(8, min(max_right, 12 + 1200 - second_right)),
        )
        self.assertEqual(checks.pop("bottomMargin"), 60)
        self.assertTrue(all(checks.values()), checks)


if __name__ == "__main__":
    unittest.main()
