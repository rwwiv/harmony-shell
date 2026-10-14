import ".."
import "../Vpn.js" as Vpn
import QtQuick
import QtTest
import "TailscaleFixture.js" as Tailscale

TestCase {
    id: testCase

    function fixture() {
        const controller = createTemporaryObject(controllerFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            "controller": controller
        });
        copySpy.target = menu;
        copySpy.clear();
        wait(0);
        return {
            "controller": controller,
            "menu": menu
        };
    }

    function test_normalization_rejects_partial_and_unknown_types() {
        verify(!Vpn.valid(null));
        for (const state of ["Future", "toString", null, 1.5])
            verify(!Vpn.valid(Tailscale.snapshot(state === null ? "Future" : state)));
        verify(!Vpn.valid({
            "tailscale": "connected"
        }));
        compare(Vpn.view(Tailscale.snapshot("disconnected")).summary, "Tailscale: Disconnected");
        compare(Vpn.view(Tailscale.snapshot()).connected, true);
    }

    function test_shield_states_have_stable_geometry_and_distinct_raster() {
        const button = createTemporaryObject(buttonFactory, testCase);
        const width = button.width;
        const images = [];
        for (const state of ["connected", "disconnected", "unknown"]) {
            button.snapshot = state === "unknown" ? null : Tailscale.snapshot(state);
            verify(waitForRendering(button));
            compare(button.width, width);
            images.push(grabImage(button.loadedContent));
        }
        verify(!images[0].equals(images[1]));
        verify(!images[1].equals(images[2]));
    }

    function test_no_implicit_write_and_addresses_without_copy() {
        const f = fixture();
        f.menu.reset();
        compare(f.controller.calls.length, 0);
        compare(copySpy.count, 0);
        compare(findChild(f.menu, "copyTailscaleIP"), null);
        compare(findChild(f.menu, "vpnIPv4").text, "100.64.0.1");
        mouseClick(findChild(f.menu, "tailscaleConnect"));
        compare(f.controller.calls, [["enabled", false]]);
        compare(f.menu.vpnState.connected, true);
    }

    function test_exit_choices_and_escape_stay_inside_menu() {
        const f = fixture();
        const button = findChild(f.menu, "exitNodeChooser");
        mouseClick(button.field);
        verify(f.menu.choosingExit);
        verify(f.menu.handleEscape());
        verify(button.field.activeFocus);
        verify(!f.menu.handleEscape());
        mouseClick(button.field);
        wait(50);
        f.menu.closeDropdown();
        mouseClick(findChild(f.menu, "exitNodeEnabled"));
        compare(f.controller.calls, [["exit-node", ""]]);
        compare(f.controller.snapshot.exitNode, "100.64.0.2");
        verify(!f.menu.choosingExit);
    }

    function test_advanced_preferences_shown_pending_and_failure_roll_back() {
        const f = fixture();
        const disclosure = findChild(f.menu, "tailscaleAdvanced");
        const details = findChild(f.menu, "tailscaleDetails");
        fuzzyCompare(disclosure.label.mapToItem(f.menu, 0, 0).x, details.label.mapToItem(f.menu, 0, 0).x, 0.5);
        mouseClick(findChild(f.menu, "tailscaleAdvanced"));
        wait(50);
        mouseClick(findChild(f.menu, "acceptDns"));
        compare(f.controller.calls, [["accept-dns", false]]);
        compare(findChild(f.menu, "acceptDns").value, false);
        f.controller.actionBusy = true;
        for (const name of ["acceptDns", "acceptRoutes", "allowLan", "tailscaleConnect"])
            verify(findChild(f.menu, name).enabled);
        f.controller.actionBusy = false;
        f.controller.actionError = "Permission denied";
        compare(findChild(f.menu, "vpnError").text, "Permission denied");
        compare(findChild(f.menu, "acceptDns").value, true);
        f.menu.reset();
        verify(!f.menu.advanced);
    }

    function test_background_diagnostics_stay_quiet_and_action_errors_stay_local() {
        const f = fixture();
        const error = findChild(f.menu, "vpnError");
        compare(findChild(f.menu, "vpnHealth"), null);
        verify(!error.visible);
        const snap = Tailscale.snapshot();
        snap.health = true;
        f.controller.snapshot = snap;
        wait(0);
        compare(findChild(f.menu, "vpnHealth"), null);
        verify(!error.visible);
        compare(error.text, "");
        f.controller.available = false;
        f.controller.errorText = "Invalid Tailscale response";
        f.menu.errorText = f.controller.errorText;
        verify(!error.visible);
        compare(f.menu.snapshot, null);
        verify(!f.menu.vpnState.connected);
        compare(findChild(f.menu, "vpnStatus").text, "Unknown");
        for (const name of ["tailscaleConnect", "allowLan", "acceptDns", "acceptRoutes"])
            verify(!findChild(f.menu, name).enabled);
        f.controller.actionError = "Change not confirmed";
        verify(error.visible);
        compare(error.text, "Change not confirmed");
        f.controller.available = true;
        f.controller.errorText = "Permission denied";
        f.controller.actionError = "Permission denied";
        compare(error.text, "Permission denied");
        f.controller.snapshot = Tailscale.snapshot();
        verify(error.visible);
        f.controller.actionError = "";
        verify(!error.visible);
        compare(f.controller.calls.length, 0);
    }

    function test_auth_and_setup_states_keep_recovery_context() {
        const f = fixture();
        const explanations = {"needs-login": "Sign in with the Tailscale app to connect.",
            "needs-approval": "Approve this device in the Tailscale admin console.",
            "other-user": "Another user on this computer is signed in to Tailscale."};
        for (const state of ["needs-login", "needs-approval", "other-user"]) {
            const snap = Tailscale.snapshot(state);
            snap.canToggle = false;
            f.controller.snapshot = snap;
            compare(findChild(f.menu, "vpnSetup").text, explanations[state]);
            verify(!findChild(f.menu, "tailscaleConnect").enabled);
        }
        const snap = Tailscale.snapshot("disconnected");
        snap.canToggle = false;
        f.controller.snapshot = snap;
        compare(findChild(f.menu, "vpnSetup").text, "");
        verify(!findChild(f.menu, "vpnSetup").visible);
    }

    function test_status_words_and_code_precedence() {
        const words = {connected: "Connected", disconnected: "Disconnected", connecting: "Connecting…",
            "needs-login": "Signed out", "needs-approval": "Needs approval", "other-user": "In use by another user", "not-ready": "Unknown"};
        for (const state of Object.keys(words)) compare(Vpn.statusWord(Tailscale.snapshot(state), ""), words[state]);
        compare(Vpn.statusWord(Tailscale.snapshot(), "service-unavailable"), "Not running");
        for (const code of Object.keys(Vpn.labels).filter(code => code !== "service-unavailable"))
            compare(Vpn.statusWord(Tailscale.snapshot(), code), "Unknown");
        compare(Vpn.statusWord(null, ""), "Unknown");
    }

    function test_account_chooser_and_no_address() {
        const f = fixture();
        f.menu.advanced = true;
        wait(50);
        mouseClick(findChild(f.menu, "accountChooser").field);
        verify(f.menu.choosingAccount);
        verify(f.menu.handleEscape());
        verify(findChild(f.menu, "accountChooser").field.activeFocus);
        const snap = Tailscale.snapshot();
        snap.ips = [];
        snap.exitNode = "";
        f.controller.snapshot = snap;
        compare(findChild(f.menu, "copyTailscaleIP"), null);
        verify(!findChild(f.menu, "allowLan").enabled);
    }

    function test_exit_and_saved_account_selection_use_validated_identifiers() {
        const f = fixture();
        f.menu.choosingExit = true;
        wait(50);
        const exits = findChild(f.menu, "exitNodeChooser");
        verify(!exits.choiceList.itemAtIndex(1).enabled);
        mouseClick(exits.choiceList.itemAtIndex(0));
        compare(f.controller.calls, [["exit-node", "100.64.0.2"]]);
        f.menu.advanced = true;
        f.menu.choosingAccount = true;
        wait(50);
        const accounts = findChild(f.menu, "accountChooser");
        verify(!accounts.choiceList.itemAtIndex(0).enabled);
        mouseClick(accounts.choiceList.itemAtIndex(1));
        compare(f.controller.calls[1], ["switch", "two"]);
        verify(!f.menu.choosingAccount);
        compare(f.controller.snapshot.profile, "one");
    }

    name: "Tailscale"
    width: 430
    height: 1000
    visible: true
    when: windowShown

    Component {
        id: buttonFactory

        VpnButton {}
    }

    Component {
        id: menuFactory

        VpnMenu {
            animationsEnabled: false
        }
    }

    Component {
        id: controllerFactory

        VpnPanelFixture {}
    }

    SignalSpy {
        id: copySpy

        signalName: "copyRequested"
    }
}
