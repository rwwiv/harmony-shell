# Harmony symbol outlines

`HarmonyOutlines.js` contains the full U+548C (`uni548C`, 和) outlines extracted
from Mochiy Pop One 2.000 and Dela Gothic One 1.005. These are vector artwork,
not a runtime font module. `HarmonySymbolIcon.qml` uses Qt's curve renderer and
winding fill; both bar and header consume the same immutable path objects.

Source: official `google/fonts`, revision
`7085eb89a950e85db5b166b7a58d414544b4140c`:

- [Dela Gothic One](https://github.com/google/fonts/blob/7085eb89a950e85db5b166b7a58d414544b4140c/ofl/delagothicone/DelaGothicOne-Regular.ttf), SHA-256 `4ff87a0965f1b0505e5a2c58424bc6ad3cff27e56a82f21c2fc9d6b0e3857ee2`.
- [Mochiy Pop One](https://github.com/google/fonts/blob/7085eb89a950e85db5b166b7a58d414544b4140c/ofl/mochiypopone/MochiyPopOne-Regular.ttf), SHA-256 `9e009430e1316c271a5f34759c6b65fc343c4e806f193042528887e7235a92c6`.

Original copyright notices and SIL OFL 1.1 texts are preserved verbatim in
`dela-gothic-one-OFL.txt` and `mochiy-pop-one-OFL.txt`. `outlines.json` preserves
source bounds, URLs, glyph names, versions, hashes and paths from the approved
`~/Pictures/harmony-symbol-study/dela-vs-mochiy/` study. FontTools 4.66.1 used
BoundsPen, SVGPathPen and TransformPen to translate exact ink bounds, flip Y,
and scale uniformly to 100px ink height. No contour changes or synthetic weight.
Original fonts remain in the study's `sources/`; they are not loaded here.

Bar ink height is 14px for both variants (Mochiy width 13.4793px, Dela 17.8570px).
The fixed 23×18px canvas is retained from the initial 18px trial; reducing inner
paint leaves all button and neighbor geometry stable. Headers uniformly fit the
same paths inside 40×40px, leaving all layout and hit geometry unchanged on swap.
