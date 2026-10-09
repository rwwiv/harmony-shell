import QtQuick
import QtTest
import ".."

Rectangle {
    id: fixture
    width: 32
    height: 32
    color: "black"
    Component {
        id: audioComponent
        AudioIcon {
            width: 16
            height: 16
        }
    }

    TestCase {
        name: "CustomAudio"
        when: windowShown

        function test_ripple_profile_routes_to_speaker_and_microphone_vectors() {
            const icon = createTemporaryObject(audioComponent, fixture, {
                profile: "ripple"
            });
            verify(icon.ripple);
            verify(findChild(icon, "speakerVector").visible);
            compare(icon.resolvedFontFamily, "QML vector");
            icon.microphone = true;
            verify(!findChild(icon, "speakerVector").visible);
            verify(icon.ripple);
            verify(!findChild(icon, "audioGlyph").visible);
            verify(findChild(icon, "microphoneVector").visible);
            compare(icon.resolvedFontFamily, "QML vector");
            icon.profile = "waybar";
            icon.microphone = false;
            verify(!icon.ripple);
        }
    }
}
