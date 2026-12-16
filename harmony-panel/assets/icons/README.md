# Heavy artwork

`HeavyArtwork.js` contains the hand-authored closed contours approved in
`~/Pictures/harmony-graphic-icons-study/artwork.py` on 2026-10-06. `HeavyIcon.qml`
renders them with Qt's curve renderer, caller-supplied foreground and transparent
even-odd counters. No additional font, bitmap or icon-pack dependency is used.
The Dela and Mochiy outlines and original OFL notices are in
[`components/assets/symbols/`](../../../components/assets/symbols/).

The 32 study states map to existing observations. Battery level is continuous.
Following the user's lower-cutout feedback, charging/hold retains the original
body, badges and fill; its lower 2px rail now reaches x20 instead of x18.
Hold's upper rail ends at x19, leaving one native pixel before the plug prong
at x20. Charging's upper rail still ends at x20. Those are the only two study
states with revised contours; production paths are canonical in `HeavyArtwork.js`.

`IconStyle.heavy` defaults false. The shell alone binds the validated
`appearance.heavy` snapshot; the singleton never imports services. False restores
the previous native icon profile and Mochiy; true selects this entire family and
Dela. App-owned tray images, semantic dots, text and ancillary artwork are excluded.
