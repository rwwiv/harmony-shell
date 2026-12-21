# Harmony theme for the Hyprland preview share picker

An optional dark GTK stylesheet for `hyprland-preview-share-picker`, using
Harmony's warm surfaces and underlined active tab. The tab focus marker uses
Harmony's default dark accent; it doesn't follow the live accent setting.
It doesn't change thumbnails, click counts, or restore-token behavior.
It uses the picker's default CSS class names. Harmony's installer doesn't
install or activate it.

Preview the theme without changing your settings:

```sh
hyprland-preview-share-picker -c ~/Projects/harmony-shell/integrations/hyprland/share-picker/config.yaml
```

When launched directly, there is no window list from the portal. Use Outputs
or Region to inspect the styling, then press Esc to close.

To use the theme for actual sharing, set `stylesheets` in
`~/.config/hyprland-preview-share-picker/config.yaml` (under `$XDG_CONFIG_HOME`
if set). Keep your other settings and point the stylesheet entry at this file:

```yaml
stylesheets:
  - /home/you/Projects/harmony-shell/integrations/hyprland/share-picker/harmony.css
```

The picker reads the file on its next launch. On the tested version, the last
successfully loaded stylesheet wins; the files don't stack. Remove the
Harmony entry or restore your previous value to revert. No portal restart
is needed.
