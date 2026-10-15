import QtQuick
import QtTest
import ".." as Panel
import "../AudioIcons.js" as AudioIcons

Rectangle {
    id: fixture
    width: 64
    height: 64
    color: "black"

    // Keep the test self-contained: these files are registered only in this
    // test process, rather than relying on fonts installed on the host.
    FontLoader {
        id: tablerFont
        source: Qt.resolvedUrl("../assets/fonts/tabler-icons.ttf")
    }
    FontLoader {
        id: symbolsFont
        source: Qt.resolvedUrl("../assets/fonts/material-symbols-rounded.ttf")
    }

    Component {
        id: iconComponent
        Panel.GlyphIcon {
            x: 24
            y: 24
            width: 16
            height: 16
        }
    }
    Component {
        id: menuComponent
        Panel.AudioMenu {
            width: 276
            available: true
            volume: 0.5
            devices: [
                {
                    id: 7,
                    name: "Speakers",
                    selected: true
                }
            ]
        }
    }

    TestCase {
        name: "AudioIcons"
        when: windowShown
        function test_tray_codepoints_cover_every_profile() {
            const codes = {
                waybar: [0xf09fe, 0xf0766],
                material: [0xf09fe, 0xf0766],
                fontawesome: [0xf09fe, 0xf10c],
                tabler: [0xeb2d, 0xea6b],
                symbols: [0xe53b, 0xef4a]
            };
            for (const profile of Object.keys(codes)) {
                compare(AudioIcons.utility("layers", profile), String.fromCodePoint(codes[profile][0]));
                compare(AudioIcons.utility("circle", profile), String.fromCodePoint(codes[profile][1]));
                verify(AudioIcons.utility("layers", profile).length > 0);
                verify(AudioIcons.utility("circle", profile).length > 0);
            }
        }
        function test_search_codepoints_cover_every_profile() {
            for (const profile of ["waybar", "material"])
                compare(AudioIcons.utility("search", profile), String.fromCodePoint(0xf0349));
            compare(AudioIcons.utility("search", "fontawesome"), String.fromCodePoint(0xf002));
            compare(AudioIcons.utility("search", "tabler"), String.fromCodePoint(0xeb1c));
            compare(AudioIcons.utility("search", "symbols"), String.fromCodePoint(0xe8b6));
        }

        SignalSpy {
            id: muteSpy
            signalName: "muteRequested"
        }
        SignalSpy {
            id: volumeSpy
            signalName: "volumeRequested"
        }
        SignalSpy {
            id: deviceSpy
            signalName: "deviceRequested"
        }

        function cleanup() {
            fixture.color = "black";
            muteSpy.target = null;
            volumeSpy.target = null;
            deviceSpy.target = null;
        }

        function childNamed(item, name) {
            if (item.objectName === name)
                return item;
            if (item.contentItem) {
                const withinContent = childNamed(item.contentItem, name);
                if (withinContent !== null)
                    return withinContent;
            }
            for (const child of item.children) {
                const found = childNamed(child, name);
                if (found !== null)
                    return found;
            }
            return null;
        }

        function darkestRed(image) {
            let minimum = 255;
            for (let y = 0; y < image.height; ++y)
                for (let x = 0; x < image.width; ++x)
                    minimum = Math.min(minimum, image.red(x, y));
            return minimum;
        }

        function brightestRed(image) {
            let maximum = 0;
            for (let y = 0; y < image.height; ++y)
                for (let x = 0; x < image.width; ++x)
                    maximum = Math.max(maximum, image.red(x, y));
            return maximum;
        }

        function test_private_font_loaders_report_packaged_family_names() {
            tryVerify(() => tablerFont.status === FontLoader.Ready && symbolsFont.status === FontLoader.Ready, 1000, "packaged icon fonts must load in the test process");
            compare(tablerFont.name, "tabler-icons");
            compare(symbolsFont.name, "Material Symbols Rounded");
        }

        function test_new_profile_helpers_map_every_shared_glyph_data() {
            return [
                {
                    tag: "tabler speaker zero",
                    profile: "tabler",
                    microphone: false,
                    muted: false,
                    volume: 0,
                    code: 0xeb50
                },
                {
                    tag: "tabler speaker audible low",
                    profile: "tabler",
                    microphone: false,
                    muted: false,
                    volume: 0.1,
                    code: 0xeb4f
                },
                {
                    tag: "tabler speaker medium",
                    profile: "tabler",
                    microphone: false,
                    muted: false,
                    volume: 0.5,
                    code: 0xeb4f
                },
                {
                    tag: "tabler speaker high",
                    profile: "tabler",
                    microphone: false,
                    muted: false,
                    volume: 1,
                    code: 0xeb51
                },
                {
                    tag: "tabler speaker muted",
                    profile: "tabler",
                    microphone: false,
                    muted: true,
                    volume: 1,
                    code: 0xf1c3
                },
                {
                    tag: "tabler speaker overamplified",
                    profile: "tabler",
                    microphone: false,
                    muted: false,
                    volume: 1.01,
                    code: 0xeb51
                },
                {
                    tag: "tabler microphone",
                    profile: "tabler",
                    microphone: true,
                    muted: false,
                    volume: 0,
                    code: 0xeaf0
                },
                {
                    tag: "tabler microphone muted",
                    profile: "tabler",
                    microphone: true,
                    muted: true,
                    volume: 0,
                    code: 0xed16
                },
                {
                    tag: "symbols speaker zero",
                    profile: "symbols",
                    microphone: false,
                    muted: false,
                    volume: 0,
                    code: 0xe04e
                },
                {
                    tag: "symbols speaker audible low",
                    profile: "symbols",
                    microphone: false,
                    muted: false,
                    volume: 0.1,
                    code: 0xe04d
                },
                {
                    tag: "symbols speaker medium",
                    profile: "symbols",
                    microphone: false,
                    muted: false,
                    volume: 0.5,
                    code: 0xe04d
                },
                {
                    tag: "symbols speaker high",
                    profile: "symbols",
                    microphone: false,
                    muted: false,
                    volume: 1,
                    code: 0xe050
                },
                {
                    tag: "symbols speaker muted",
                    profile: "symbols",
                    microphone: false,
                    muted: true,
                    volume: 1,
                    code: 0xe04f
                },
                {
                    tag: "symbols speaker overamplified",
                    profile: "symbols",
                    microphone: false,
                    muted: false,
                    volume: 1.01,
                    code: 0xe050
                },
                {
                    tag: "symbols microphone",
                    profile: "symbols",
                    microphone: true,
                    muted: false,
                    volume: 0,
                    code: 0xe31d
                },
                {
                    tag: "symbols microphone muted",
                    profile: "symbols",
                    microphone: true,
                    muted: true,
                    volume: 0,
                    code: 0xe02b
                }
            ];
        }

        function test_new_profile_helpers_map_every_shared_glyph(data) {
            compare(AudioIcons.glyph(data.microphone, data.muted, data.volume, data.profile).codePointAt(0), data.code);
            const utilityCodes = data.profile === "tabler" ? {
                down: 0xea5f,
                up: 0xea62,
                check: 0xea5e
            } : {
                down: 0xe313,
                up: 0xe316,
                check: 0xe668
            };
            for (const name of ["down", "up", "check"])
                compare(AudioIcons.utility(name, data.profile).codePointAt(0), utilityCodes[name]);
        }

        function test_new_profile_glyphs_render_in_active_and_inverse_colours_data() {
            return [
                {
                    tag: "tabler speaker zero",
                    profile: "tabler",
                    glyph: AudioIcons.glyph(false, false, 0, "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "tabler speaker low",
                    profile: "tabler",
                    glyph: AudioIcons.glyph(false, false, 0.1, "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "tabler speaker medium",
                    profile: "tabler",
                    glyph: AudioIcons.glyph(false, false, 0.5, "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "tabler speaker high",
                    profile: "tabler",
                    glyph: AudioIcons.glyph(false, false, 1, "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "tabler speaker muted",
                    profile: "tabler",
                    glyph: AudioIcons.glyph(false, true, 1, "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "tabler speaker overamplified",
                    profile: "tabler",
                    glyph: AudioIcons.glyph(false, false, 1.01, "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "tabler microphone",
                    profile: "tabler",
                    glyph: AudioIcons.glyph(true, false, 0.5, "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "tabler microphone muted",
                    profile: "tabler",
                    glyph: AudioIcons.glyph(true, true, 0.5, "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "tabler chevron down",
                    profile: "tabler",
                    glyph: AudioIcons.utility("down", "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "tabler chevron up",
                    profile: "tabler",
                    glyph: AudioIcons.utility("up", "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "tabler check",
                    profile: "tabler",
                    glyph: AudioIcons.utility("check", "tabler"),
                    family: "tabler-icons"
                },
                {
                    tag: "symbols speaker zero",
                    profile: "symbols",
                    glyph: AudioIcons.glyph(false, false, 0, "symbols"),
                    family: "Material Symbols Rounded"
                },
                {
                    tag: "symbols speaker low",
                    profile: "symbols",
                    glyph: AudioIcons.glyph(false, false, 0.1, "symbols"),
                    family: "Material Symbols Rounded"
                },
                {
                    tag: "symbols speaker medium",
                    profile: "symbols",
                    glyph: AudioIcons.glyph(false, false, 0.5, "symbols"),
                    family: "Material Symbols Rounded"
                },
                {
                    tag: "symbols speaker high",
                    profile: "symbols",
                    glyph: AudioIcons.glyph(false, false, 1, "symbols"),
                    family: "Material Symbols Rounded"
                },
                {
                    tag: "symbols speaker muted",
                    profile: "symbols",
                    glyph: AudioIcons.glyph(false, true, 1, "symbols"),
                    family: "Material Symbols Rounded"
                },
                {
                    tag: "symbols speaker overamplified",
                    profile: "symbols",
                    glyph: AudioIcons.glyph(false, false, 1.01, "symbols"),
                    family: "Material Symbols Rounded"
                },
                {
                    tag: "symbols microphone",
                    profile: "symbols",
                    glyph: AudioIcons.glyph(true, false, 0.5, "symbols"),
                    family: "Material Symbols Rounded"
                },
                {
                    tag: "symbols microphone muted",
                    profile: "symbols",
                    glyph: AudioIcons.glyph(true, true, 0.5, "symbols"),
                    family: "Material Symbols Rounded"
                },
                {
                    tag: "symbols chevron down",
                    profile: "symbols",
                    glyph: AudioIcons.utility("down", "symbols"),
                    family: "Material Symbols Rounded"
                },
                {
                    tag: "symbols chevron up",
                    profile: "symbols",
                    glyph: AudioIcons.utility("up", "symbols"),
                    family: "Material Symbols Rounded"
                },
                {
                    tag: "symbols check",
                    profile: "symbols",
                    glyph: AudioIcons.utility("check", "symbols"),
                    family: "Material Symbols Rounded"
                }
            ];
        }

        function test_new_profile_glyphs_render_in_active_and_inverse_colours(data) {
            const family = data.profile === "tabler" ? tablerFont.name : symbolsFont.name;
            compare(family, data.family);
            const icon = createTemporaryObject(iconComponent, fixture, {
                text: data.glyph,
                fontFamily: family,
                fontSize: AudioIcons.fontSize(false, data.profile),
                fontAxes: AudioIcons.axes(data.profile),
                color: "#e0e0e0"
            });
            verify(icon !== null);
            verify(waitForRendering(icon));
            compare(icon.fontFamily, family);
            compare(icon.resolvedFontFamily, family);
            compare(JSON.stringify(icon.fontAxes), JSON.stringify(AudioIcons.axes(data.profile)));
            verify(brightestRed(grabImage(fixture)) > 200, data.tag + " must render in the active colour");

            fixture.color = "#e0e0e0";
            icon.color = "#4a4a4a";
            verify(waitForRendering(icon));
            // Thin diagonal outlines can leave every pixel slightly antialiased.
            fuzzyCompare(darkestRed(grabImage(fixture)), 74, 4, data.tag + " must render the inverse colour");
            icon.destroy();
        }

        function test_profile_helpers_cover_cycles_labels_and_reference_profiles_data() {
            return [
                {
                    tag: "tabler",
                    profile: "tabler",
                    label: "Tabler",
                    family: "tabler-icons",
                    size: 20
                },
                {
                    tag: "symbols",
                    profile: "symbols",
                    label: "Material Symbols Rounded",
                    family: "Material Symbols Rounded",
                    size: 20
                },
                {
                    tag: "material reference",
                    profile: "material",
                    label: "Material Design",
                    family: "JetBrainsMono Nerd Font",
                    size: 18
                },
                {
                    tag: "font awesome reference",
                    profile: "fontawesome",
                    label: "Font Awesome",
                    family: "JetBrainsMono Nerd Font",
                    size: 16
                }
            ];
        }

        function test_profile_helpers_cover_cycles_labels_and_reference_profiles(data) {
            verify(AudioIcons.availableProfiles.includes(data.profile));
            compare(AudioIcons.label(data.profile), data.label);
            compare(AudioIcons.fontFamily(data.profile), data.family);
            compare(AudioIcons.fontSize(false, data.profile), data.size);
            verify(AudioIcons.glyph(false, false, 0.5, data.profile).length > 0);
            compare(AudioIcons.utility("unknown", data.profile), "");
        }

        function test_changing_new_menu_profiles_rebinds_all_menu_icons_without_audio_requests_data() {
            return [
                {
                    tag: "tabler",
                    profile: "tabler",
                    family: "tabler-icons"
                },
                {
                    tag: "symbols",
                    profile: "symbols",
                    family: "Material Symbols Rounded"
                }
            ];
        }

        function test_selectable_profiles_use_three_speaker_states() {
            compare(AudioIcons.label("waybar"), "Waybar");
            compare(AudioIcons.label("ripple"), "Custom");
            for (const profile of ["waybar", "ripple"]) {
                compare(AudioIcons.glyph(false, false, 0, profile).codePointAt(0), 0xf057f);
                for (const volume of [0.0001, 0.1, 0.5, 1, 1.01, 1.5, 3])
                    compare(AudioIcons.glyph(false, false, volume, profile).codePointAt(0), 0xf1120);
                for (const volume of [0, 0.5, 1.5])
                    compare(AudioIcons.glyph(false, true, volume, profile).codePointAt(0), 0xf0581);
            }
            compare(AudioIcons.glyph(true, false, 0.5, "waybar"), "󰍬");
            compare(AudioIcons.glyph(true, true, 0.5, "waybar"), "󰍭");
            compare(AudioIcons.fontSize(false, "waybar"), 16);
        }

        function test_changing_new_menu_profiles_rebinds_all_menu_icons_without_audio_requests(data) {
            const menu = createTemporaryObject(menuComponent, fixture, {
                iconProfile: "material",
                iconFontFamily: "JetBrainsMono Nerd Font"
            });
            verify(menu !== null);
            muteSpy.target = menu;
            volumeSpy.target = menu;
            deviceSpy.target = menu;
            menu.iconProfile = data.profile;
            menu.iconFontFamily = data.profile === "tabler" ? tablerFont.name : symbolsFont.name;
            const deviceButton = childNamed(menu, "deviceButton");
            verify(deviceButton !== null);
            deviceButton.click();
            const selector = childNamed(menu, "deviceSelector");
            tryVerify(() => selector.choiceList.itemAtIndex(0) !== null, 1000);
            const chevron = selector.caretSlot.children[0];
            const muteIcon = childNamed(childNamed(menu, "muteIconLabel"), "audioGlyph");
            const check = childNamed(selector.choiceList.itemAtIndex(0), "selectionMark");
            compare(chevron.text, AudioIcons.utility("up", data.profile));
            compare(check.text, "✓");
            compare(check.font.family, selector.choiceList.itemAtIndex(0).font.family);
            compare(check.opacity, 1);
            compare(muteIcon.text, AudioIcons.glyph(false, false, 0.5, data.profile));
            for (const icon of [chevron, muteIcon]) {
                compare(icon.fontFamily, data.family);
                compare(JSON.stringify(icon.fontAxes), JSON.stringify(AudioIcons.axes(data.profile)));
            }
            compare(muteSpy.count, 0);
            compare(volumeSpy.count, 0);
            compare(deviceSpy.count, 0);
            menu.destroy();
        }
    }
}
