import QtQuick
import QtTest
import Quickshell.Services.UPower
import ".."

TestCase {
    id: test
    name: "PowerProfileState"
    Component {
        id: fakeComponent
        QtObject {
            property int profile: PowerProfile.Balanced
            property bool hasPerformanceProfile: false
            property int changes: 0
            onProfileChanged: changes++
        }
    }
    Component {
        id: stateComponent
        PowerProfileState {}
    }
    function makeState() {
        return createTemporaryObject(stateComponent, test, {
            service: createTemporaryObject(fakeComponent, test)
        });
    }
    function test_native_capabilities_are_reactive() {
        const state = makeState();
        compare(state.profiles, ["power-saver", "balanced"]);
        compare(state.activeProfile, "balanced");
        state.service.hasPerformanceProfile = true;
        compare(state.profiles, ["power-saver", "balanced", "performance"]);
        state.service.hasPerformanceProfile = false;
        compare(state.profiles, ["power-saver", "balanced"]);
    }
    function test_requests_write_native_enum_and_follow_external_changes() {
        const state = makeState();
        state.service.hasPerformanceProfile = true;
        for (const row of [["performance", PowerProfile.Performance], ["power-saver", PowerProfile.PowerSaver], ["balanced", PowerProfile.Balanced]]) {
            state.requestProfile(row[0]);
            compare(state.service.profile, row[1]);
            compare(state.activeProfile, row[0]);
        }
        state.service.profile = PowerProfile.PowerSaver;
        compare(state.activeProfile, "power-saver");
        compare(state.service.changes, 4);
    }
    function test_unsupported_invalid_and_duplicate_requests_do_not_write() {
        const state = makeState();
        for (const id of ["performance", "balanced", "turbo", "", "balanced; cmd"])
            state.requestProfile(id);
        compare(state.service.changes, 0);
        state.service.profile = -1;
        compare(state.activeProfile, "");
        compare(state.profiles, []);
        state.requestProfile("balanced");
        compare(state.service.profile, -1);
    }
    function test_default_service_is_native_singleton() {
        const state = createTemporaryObject(stateComponent, test);
        compare(state.service, PowerProfiles);
        PowerProfiles.profile = PowerProfile.PowerSaver;
        compare(state.activeProfile, "power-saver");
        PowerProfiles.profile = PowerProfile.Balanced;
    }
}
