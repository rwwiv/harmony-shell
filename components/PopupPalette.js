.pragma library
.import "PanelStyle.js" as Style

function defaults() {
    return Object.freeze({
        surface: Object.freeze({color: String(Style.popupBase), opacity: Style.popupSurfaceOpacity}),
        list: Object.freeze({color: "#2A2725", opacity: 0.60}),
        button: Object.freeze({normal: "#34312E", hover: "#3E3B37", focus: "#413D39", pressed: "#48443F", disabled: "#2A2725", priority: "#5F5953", priorityHover: "#69635C", priorityPressed: "#746D66", opacity: 1}),
        text: Object.freeze({foreground: "#D1D4D1", secondary: "#B0B4AE", disabled: "#888F94", error: "#DE6E7C"}),
        accent: Object.freeze({enabled: true, color: "#B77E64", foreground: "#1C1917"}),
        attention: Object.freeze({color: "#F07083"}),
        edge: Object.freeze({color: "#b4bdc3", opacity: 0.10}),
        shadow: Object.freeze({color: "#000000", opacity: 0.10})
    });
}
