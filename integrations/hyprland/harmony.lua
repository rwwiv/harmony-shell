-- Harmony integration: outside-press handling and Polkit window presentation.
-- No exec, polling, synthetic input, or input consumption.
-- All rectangles are logical pixels.
local M = {}
local registrations = {}
local revisions = {}
local retired = {}
local sequence = 0

local audio_actions = {
  ["audio-output"] = true, ["audio-input"] = true,
  ["mute-output"] = true, ["mute-input"] = true,
}

-- Native callbacks publish to the already-running shell, without exec/IPC clients.
function M.audio(action, value)
  if not audio_actions[action] or type(value) ~= "number" or value % 1 ~= 0
    or math.abs(value) > 100 or (action:match("^mute%-") and value ~= 0) then
    error("harmony audio: invalid input")
  end
  if os.getenv("HARMONY_NATIVE_AUDIO_INPUT") == "0" then
    -- Explicit rollback only, never a retry after publishing an event.
    local path = (os.getenv("HOME") .. "/.local/share/harmony/panel.qml"):gsub("'", "'\\''")
    hl.dispatch(hl.dsp.exec_cmd("timeout --kill-after=1s 2s /usr/bin/quickshell ipc --path '"
      .. path .. "' call -- osd admitV1 " .. action .. " " .. value .. " '' ''"))
    return
  end
  hl.dispatch(hl.dsp.event("harmony-osd-v1|" .. action .. "|" .. value))
end

local function retire(id)
  registrations[id] = nil
  retired[#retired + 1] = id
  if #retired > 128 then
    local oldest = table.remove(retired, 1)
    if not registrations[oldest] then revisions[oldest] = nil end
  end
end

local function finite(value)
  return type(value) == "number" and value == value and math.abs(value) < 1e9
end

local function rect(value)
  return type(value) == "table" and finite(value.x) and finite(value.y)
    and finite(value.w) and finite(value.h) and value.w > 0 and value.h > 0
end

local function contains(box, x, y)
  return x >= box.x and y >= box.y and x < box.x + box.w and y < box.y + box.h
end

local function emit(value, kind, inner)
  hl.dispatch(hl.dsp.event(table.concat({"harmony-outside-v1", value.id,
    value.revision, kind, sequence, inner or 0}, "|")))
end

local function valid_surface(value)
  if type(value) ~= "table" or type(value.namespace) ~= "string"
    or not value.namespace:match("^harmony%-") or type(value.screen) ~= "string"
    or not ({only = true, left = true, right = true})[value.side]
    or type(value.rects) ~= "table" or #value.rects > 32 then return false end
  for _, box in ipairs(value.rects) do if not rect(box) then return false end end
  return true
end

-- A dispatcher factory, callable via Quickshell's Hyprland.dispatch. Updates
-- and acknowledgments share compositor ordering with physical press callbacks.
function M.update(value)
  return function()
    if type(value) ~= "table" or type(value.id) ~= "string"
      or not value.id:match("^[%d%-]+$") or #value.id > 96
      or not finite(value.revision) or value.revision % 1 ~= 0 then
      error("harmony outside-press: invalid registration identity")
    end
    if value.revision <= (revisions[value.id] or -1) then return end
    revisions[value.id] = value.revision
    if not value.active then
      retire(value.id)
      emit(value, "ack")
      return
    end
    if not finite(value.pid) or not ({panel = true, history = true, decision = true})[value.role]
      or type(value.surfaces) ~= "table" or #value.surfaces == 0 or #value.surfaces > 8
      or type(value.inner) ~= "table" or #value.inner > 32 then
      error("harmony outside-press: invalid registration")
    end
    for _, surface in ipairs(value.surfaces) do
      if not valid_surface(surface) then error("harmony outside-press: invalid surface") end
    end
    for _, inner in ipairs(value.inner) do
      if not valid_surface(inner.surface) or not rect(inner.rect) then
        error("harmony outside-press: invalid inner layer")
      end
    end
    registrations[value.id] = value
    emit(value, "ack")
  end
end

local function native_surface(value, surface, layers)
  local matches = {}
  for _, layer in ipairs(layers) do
    if layer.mapped and layer.pid == value.pid and layer.namespace == surface.namespace
      and layer.monitor and layer.monitor.name == surface.screen then
      matches[#matches + 1] = layer
    end
  end
  if #matches == 1 then return matches[1] end
  if #matches ~= 2 or surface.side == "only" then return nil end
  table.sort(matches, function(a, b) return a.x < b.x end)
  if matches[1].x == matches[2].x then return nil end
  return surface.side == "left" and matches[1] or matches[2]
end

local function hit(value, surface, box, layers, point)
  local native = native_surface(value, surface, layers)
  if not native or not finite(native.x) or not finite(native.y) then return nil end
  -- Renderer::arrangeLayer stores layout-global m_geometry in 0.56.2.
  -- Match ViewHitTester's cursor-to-layer translation, without another
  -- monitor offset or scale conversion. Only the registered mask is local.
  return contains(box, point.x - native.x, point.y - native.y)
end

local function classify(value, layers, point)
  -- Unknown/retired native surfaces must never dismiss a successor.
  local resolved = {}
  for _, surface in ipairs(value.surfaces) do
    local native = native_surface(value, surface, layers)
    if #surface.rects == 0 or not native or not finite(native.x)
      or not finite(native.y) then return nil end
    if resolved[native] then return nil end
    resolved[native] = true
  end
  -- Exactly one innermost layer gets this press. A menu remains open for its
  -- own inside clicks; outside closes only that layer, never its parent too.
  if #value.inner > 0 then
    local inner = value.inner[1]
    local inside = hit(value, inner.surface, inner.rect, layers, point)
    if inside == nil or inside then return nil end
    return 1
  end
  for _, surface in ipairs(value.surfaces) do
    for _, box in ipairs(surface.rects) do
      if hit(value, surface, box, layers, point) then return nil end
    end
  end
  return 0
end

function M.press()
  if next(registrations) == nil then return end
  local layers = hl.get_layers()
  local point = hl.get_cursor_pos()
  if not point or not finite(point.x) or not finite(point.y) then return end
  local shell, decision, bar = false, false, false
  for _, layer in ipairs(layers) do
    if layer.mapped then
      local name = layer.namespace
      -- The separate launcher keeps its own native modal contract.
      if name == "qs-dmenu" then return end
      shell = shell or name == "harmony-panel-popover"
      decision = decision or name:match("^harmony%-session") ~= nil
        or name == "harmony-keybinds"
      if name == "harmony-panel" and finite(layer.x) and finite(layer.y)
        and contains({x = layer.x, y = layer.y,
        -- PanelInstance's explicit input mask is its full-width frame, 38
        -- logical pixels high. Do not admit an arbitrary native host's height.
        w = layer.w, h = 38}, point.x, point.y) then bar = true end
    end
  end
  sequence = sequence + 1
  for id, value in pairs(registrations) do
    local mapped = false
    for _, surface in ipairs(value.surfaces) do
      for _, layer in ipairs(layers) do
        mapped = mapped or layer.mapped and layer.pid == value.pid
          and layer.namespace == surface.namespace
      end
    end
    -- Process crashes have no unregister callback. Retire their observations
    -- from compositor facts, not leases, polling, or a growing stale registry.
    if not mapped then
      retire(id)
    elseif not (value.bars and bar) and not (value.role == "history" and (shell or decision))
      and not (value.role == "panel" and decision) then
      local inner = classify(value, layers, point)
      if inner ~= nil then emit(value, "press", inner) end
    end
  end
end

-- Ordinary press, not click/release/drag bindings. Existing consuming bindings,
-- inhibitors, session locks and input capture continue to win as before.
for _, button in ipairs({272, 273, 274}) do
  hl.bind("mouse:" .. button, M.press, {
    non_consuming = true, ignore_mods = true, transparent = true,
    description = "Observe Harmony outside presses",
  })
end
harmony_outside = M
hl.dispatch(hl.dsp.event("harmony-outside-v1|reset"))

-- Observe release only; the compositor still owns the real lock-state change.
-- Remapped Caps/Escape therefore never manufactures a Caps Lock toggle.
for key, kind in pairs({Caps_Lock = "caps", Num_Lock = "num", Scroll_Lock = "scroll"}) do
  hl.bind(key, function()
    hl.dispatch(hl.dsp.event("harmony-lock-v1|" .. kind))
  end, {
    release = true, non_consuming = true, ignore_mods = true,
    transparent = true, locked = true, submap_universal = true,
    description = "Observe Harmony " .. kind .. " lock feedback",
  })
end

-- A normal floating auth window; QML paints only the rectangular 92% material.
hl.window_rule({
  name = "harmony-polkit-dialog",
  match = { class = "^org.quickshell$", title = "^Harmony Authentication$" },
  float = true,
  center = true,
  no_initial_focus = false,
  focus_on_activate = true,
  dim_around = true,
  border_size = 1,
  -- PopupStyle.osdEdge: neutral #b4bdc3 at 10%, independent of focus.
  border_color = "rgba(b4bdc31a) rgba(b4bdc31a)",
  rounding = 16,
  rounding_power = 4,
  no_shadow = true,
  no_blur = false,
  no_screen_share = false, -- Temporarily allow screenshots for design review.
  tag = "-default-opacity",
  opacity = "1.0 override 1.0 override 1.0 override",
})

local polkit_light_border = hl.window_rule({
  name = "light-harmony-polkit-border",
  match = { class = "^org.quickshell$", title = "^Harmony Authentication$" },
  -- PopupStyle.osdEdge: light palette foreground at 8%.
  border_color = "rgba(2c363c14) rgba(2c363c14)",
})
polkit_light_border:set_enabled(false)

-- The existing desktop scheme watcher calls this after resolving light/dark.
function M.set_color_scheme(light)
  polkit_light_border:set_enabled(light)
end

-- The resident shell handles this shortcut; no menu process or interpreter.
hl.unbind("SUPER + K")
hl.bind("SUPER + K", function()
  hl.dispatch(hl.dsp.event("harmony-keybinds-v1|toggle"))
end, { description = "Show keyboard shortcuts" })

hl.layer_rule({
  name = "harmony-keybinds",
  match = { namespace = "harmony-keybinds" },
  blur = true,
  ignore_alpha = 0,
  -- A capture must not freeze a fading shortcut sheet.
  no_anim = true,
})

hl.layer_rule({
  name = "harmony-lock-entrance",
  match = { namespace = "^harmony-lock-entrance$" },
  no_anim = true,
})

-- Native settings handoffs use terminal applications directly, without launch
-- wrappers. These rules apply only to terminals opened by Harmony itself.
hl.window_rule({
  name = "harmony-settings-terminals",
  match = { class = "^org[.]harmony[.](wiremix|bluetui|nmtui)$" },
  float = true,
  center = true,
})

return M
