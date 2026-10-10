.import "components/AudioIcons.js" as Shared

var availableProfiles = Shared.availableProfiles;
function label(profile) {
    return Shared.label(profile);
}
function fontFamily(profile) {
    return Shared.fontFamily(profile);
}
function fontSize(microphone, profile) {
    return Shared.fontSize(microphone, profile);
}
function glyph(microphone, muted, volume, profile) {
    return Shared.glyph(microphone, muted, volume, profile);
}
function utility(name, profile) {
    return Shared.utility(name, profile);
}
function axes(profile) {
    return Shared.axes(profile);
}
