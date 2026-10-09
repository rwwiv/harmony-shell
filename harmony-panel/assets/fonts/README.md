# Local icon-font assets

These fonts are loaded only by Harmony panel, not installed into
fontconfig or the desktop font selection.

- `tabler-icons.ttf`: unmodified `@tabler/icons-webfont` 3.46.0,
  https://cdn.jsdelivr.net/npm/@tabler/icons-webfont@3.46.0/dist/fonts/tabler-icons.ttf
  (MIT; see `tabler-LICENSE`).
- `material-symbols-rounded.ttf`: unmodified Google Material Design Icons
  variable font, commit `27e9ef1dbeedc13d682fece4a58e1eda4cb0961a`,
  `variablefont/MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf`
  (see `material-symbols-LICENSE`).

Glyph mappings in `AudioIcons.js` come from the matching Tabler CSS and Google's
matching `.codepoints` file. No network lookup occurs while rendering icons.

SHA-256:

```text
9920d9866628db84af956877d04ff185ee3472a9716b03a9bb958b529ae1a9da  tabler-icons.ttf
7f3a16d9aa1b6f367eadc1614ad27308ae2c0e91e617e2069f122afd9f0c3c58  material-symbols-rounded.ttf
```

The Google font's Git blob hash also matches the pinned repository object:
`a2f44a7d7200ace6a9a0186e9cdee22480d8f6a4`.
