import QtQuick
import QtTest
import "../purePowerProfiles.js" as Profiles

TestCase {
    name: "PowerProfiles"
    function test_profile_labels() {
        compare(Profiles.label("power-saver"), "Power saver");
        compare(Profiles.label("balanced"), "Balanced");
        compare(Profiles.label("performance"), "Performance");
    }
}
