// Keep state artwork independent from the native/optical glyph renderer.
var availableProfiles = ["waybar", "ripple", "tabler", "symbols", "material", "fontawesome"];

function label(profile) {
    if (profile === "waybar")
        return "Waybar";
    if (profile === "ripple")
        return "Custom";
    if (profile === "tabler")
        return "Tabler";
    if (profile === "symbols")
        return "Material Symbols Rounded";
    return profile === "fontawesome" ? "Font Awesome" : "Material Design";
}

function fontFamily(profile) {
    if (profile === "tabler")
        return "tabler-icons";
    if (profile === "symbols")
        return "Material Symbols Rounded";
    return "JetBrainsMono Nerd Font";
}

function fontSize(microphone, profile) {
    if (profile === "waybar" || profile === "ripple")
        return 16;
    if (profile === "tabler" || profile === "symbols")
        return 20;
    return microphone || profile === "fontawesome" ? 16 : 18;
}

function glyph(microphone, muted, volume, profile) {
    if (profile === "waybar" || profile === "ripple") {
        if (microphone)
            return String.fromCodePoint(muted ? 0xf036d : 0xf036c);
        // Material Design Nerd Font: volume-low, volume-source, volume-off.
        return String.fromCodePoint(muted ? 0xf0581 : volume > 0 ? 0xf1120 : 0xf057f);
    }
    if (profile === "tabler") {
        if (microphone)
            return String.fromCodePoint(muted ? 0xed16 : 0xeaf0);
        // volume-3 is a silent speaker with an x, not a low-volume state.
        return String.fromCodePoint(muted ? 0xf1c3 : volume <= 0 ? 0xeb50 : volume <= 0.5 ? 0xeb4f : 0xeb51);
    }
    if (profile === "symbols") {
        if (microphone)
            return String.fromCodePoint(muted ? 0xe02b : 0xe31d);
        return String.fromCodePoint(muted ? 0xe04f : volume <= 0 ? 0xe04e : volume <= 0.5 ? 0xe04d : 0xe050);
    }
    if (profile === "fontawesome") {
        if (microphone)
            return String.fromCodePoint(muted ? 0xf131 : 0xf130);
        if (muted)
            return "\ueee8";
        return volume <= 1 / 3 ? "\uf026" : volume <= 2 / 3 ? "\uf027" : "\uf028";
    }
    if (microphone)
        return String.fromCodePoint(muted ? 0xf036d : 0xf036c);
    if (muted)
        return String.fromCodePoint(0xf0581);
    if (volume > 1)
        return String.fromCodePoint(0xf075d);
    return String.fromCodePoint(volume <= 1 / 3 ? 0xf057f : volume <= 2 / 3 ? 0xf0580 : 0xf057e);
}

function utility(name, profile) {
    const material = {
        down: 0xf0140,
        up: 0xf0143,
        left: 0xf0141,
        right: 0xf0142,
        check: 0xf012c,
        layers: 0xf09fe,
        circle: 0xf0766,
        search: 0xf0349
    };
    const awesome = {
        down: 0xf078,
        up: 0xf077,
        left: 0xf053,
        right: 0xf054,
        check: 0xf00c,
        layers: 0xf09fe,
        circle: 0xf10c,
        search: 0xf002
    };
    const tabler = {
        down: 0xea5f,
        up: 0xea62,
        left: 0xea60,
        right: 0xea61,
        check: 0xea5e,
        layers: 0xeb2d,
        circle: 0xea6b,
        search: 0xeb1c
    };
    const symbols = {
        down: 0xe313,
        up: 0xe316,
        left: 0xe314,
        right: 0xe315,
        check: 0xe668,
        layers: 0xe53b,
        circle: 0xef4a,
        search: 0xe8b6
    };
    const code = (profile === "tabler" ? tabler : profile === "symbols" ? symbols : profile === "fontawesome" ? awesome : material)[name];
    return code ? String.fromCodePoint(code) : "";
}

function axes(profile) {
    return profile === "symbols" ? {
        FILL: 0,
        GRAD: 0,
        opsz: 20,
        wght: 400
    } : {};
}
