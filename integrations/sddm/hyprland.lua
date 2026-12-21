-- Dedicated SDDM compositor. No desktop includes, bindings or autostarts.
hl.monitor({ output = "", mode = "highrr", position = "auto", scale = "auto" })

hl.config({
    animations = { enabled = false },
    input = {
        kb_layout = "us",
        touchpad = { tap_to_click = true },
    },
    misc = {
        background_color = "rgb(100e0d)",
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        disable_scale_notification = true,
    },
    xwayland = { enabled = false },
    ecosystem = { no_update_news = true },
})
