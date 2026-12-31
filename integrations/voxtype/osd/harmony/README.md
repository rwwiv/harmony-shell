# Harmony Voxtype OSD

Standalone Voxtype custom QML package. The installed `HarmonyOsd.qml`,
`HarmonyStrip.qml`, `SettingsFile.qml`, `SettingsJson.js`, and `voxtype-osd.toml`
are regular files. No panel imports, panel services, or additional processes.

## Select the installed theme

Merge these keys into the existing `[osd]` table in
`~/.config/voxtype/config.toml`, without replacing transcription or audio settings:

```toml
[osd]
frontend = "quickshell"
style = "harmony"
layout = "custom"
```

`voxtype info styles` should list the installed package. An explicit
`style = "~/.config/voxtype/osd/harmony"` is also supported. The shipped
`voxtype-osd.toml` is the theme's package manifest, **not** a replacement for your
main Voxtype configuration. Review the QML before enabling it: custom theme QML
is trusted code, not a sandbox. Voxtype must already have a working dictation
backend and its Quickshell OSD/audio-bridge components installed.

The observed installed version is Voxtype 1.3.0. No Harmony-specific build is
required. See [Voxtype's configuration guide](https://github.com/peteonrails/voxtype/blob/dev/docs/CONFIGURATION.md#quickshell-osd-customization).

## Presentation

Material values are synchronized copies of Harmony's `PanelStyle.js` and
`PopupStyle.qml`: `Qt.darker(surfaceColor, 1.18)`, independent 65% fill alpha
matching the volume and brightness OSDs,
1px border, and independent 10% edge alpha. The pill has no outer shadow or glow. Future
panel token edits do not automatically propagate here. Surface and edge RGB
do update from `appearance.popup.surface.color` and `appearance.popup.edge.color`
in `$XDG_CONFIG_HOME/harmony/settings.jsonc` (falling back to `~/.config` for
the directory and to `settings.json` if `settings.jsonc` is absent).
Popup opacity settings do not affect this material. Invalid or missing colors
fall back to `#21201f` and `#b4bdc3`. Read and parse failures log warnings and
retain the previous colors. The fill darkens the popup RGB rather than lightening
it again.

Recording/streaming retain the 300×44 pill and 28px waveform envelope, capped
`2 * sqrt(peak)` gain, and 20px edge fade. Transcription retains its 64×32 pill
and three pulsing dots matching the login and lock screens. When Voxtype shows
a result, a small vector mark replaces the dots: a green check for success,
an amber dash for empty input or no speech, and a red cross for failure.
With motion enabled, size changes animate for 100ms. The strip stays
pill-shaped, with no clock or label.

The fullscreen custom host horizontally centers the strip at vertical center
`38 + 8 + (48 + 22) * sizeScale`, clamped to available height. The DPR boost
remains `clamp(sqrt(2 / DPR), 1, 1.25)`. Voxtype owns visibility, audio delivery,
and input pass-through. Transparent space around the strip remains unpainted;
blur depends on the compositor's rules for `voxtype-osd`.

Verify QML with `/usr/lib/qt6/bin/qmllint -I /usr/lib/qt6/qml HarmonyOsd.qml HarmonyStrip.qml`.
Offline QtQuick paint checks do not verify live compositor blur, file watching,
or desktop contrast. Package edits here do not restart the service.
