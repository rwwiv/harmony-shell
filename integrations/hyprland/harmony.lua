-- Harmony's Hyprland rules, event publishers, and outside-press observer.
-- No exec, polling, synthetic input, or input consumption.
local M = {}

-- Frame the event; the panel owns allowed actions and value ranges.
function M.osd(action, value)
  assert(type(action) == "string" and action:match("^[a-z][a-z-]*$"), "harmony OSD: invalid event field")
  hl.dispatch(hl.dsp.event(("harmony-osd-v1|%s|%d"):format(action, value)))
end

M.audio = M.osd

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

hl.layer_rule({
  name = "harmony-launcher",
  match = { namespace = "^harmony-launcher$" },
  dim_around = true,
  blur = true,
  -- Blur the card, not its drop shadow.
  ignore_alpha = 0.3,
  no_anim = false,
  animation = "fade",
})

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

-- QML owns these transitions, including switches in the shared popup.
-- The ordinary OSD still uses the compositor fade.
hl.layer_rule({
  name = "harmony-local-motion",
  match = { namespace = "^harmony-(osd-static|panel-popover|notifications|panel-hint)$" },
  no_anim = true,
})

-- Outside-press observer
--
-- Harmony registers a popup group's input masks, nested menus, and the layers
-- that suppress dismissal. Mask rectangles are in window-local logical pixels.
-- At the physical press, Hyprland matches those masks to mapped native layers
-- and translates the cursor using their layout-global origins. That geometry
-- and ordering are why this part lives in the compositor.
--
-- The observer neither grabs nor consumes the click. It reports outside
-- presses with the registration's revision and the innermost menu index, if
-- any. The panel decides what to close and rejects stale reports. Unknown or
-- ambiguous layer matches leave the popup alone.
local registrations = {}
local revisions = {}
local retired = {}
local sequence = 0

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

-- An unfocused Wayland bar can receive pointer input without keyboard modifiers.
-- Changing layer keyboard focus mid-press can end the Wayland pointer grab.
-- Only report Escape during a Ctrl+left press that began on the bar.
local bar_press = false
hl.bind("CTRL + mouse:272", function()
  bar_press = false
  local point = hl.get_cursor_pos()
  if not point or not finite(point.x) or not finite(point.y) then return end
  for _, layer in ipairs(hl.get_layers()) do
    if layer.mapped and layer.namespace == "harmony-panel" and layer.monitor
      and finite(layer.x) and finite(layer.y) and finite(layer.w) and finite(layer.h)
      and contains(layer, point.x, point.y) then
      bar_press = true
      hl.dispatch(hl.dsp.event(("harmony-ctrl-left-v1|%s|%d"):format(
        layer.monitor.name, math.floor(point.x - layer.x))))
      return
    end
  end
end, { non_consuming = true, transparent = true })

hl.bind("mouse:272", function()
  bar_press = false
end, { release = true, ignore_mods = true, non_consuming = true, transparent = true })

hl.bind("Escape", function()
  if not bar_press then return end
  bar_press = false
  hl.dispatch(hl.dsp.event("harmony-bar-escape-v1"))
end, { ignore_mods = true, non_consuming = true, transparent = true })

local function emit(value, kind, inner)
  hl.dispatch(hl.dsp.event(table.concat({"harmony-outside-v1", value.id,
    value.revision, kind, sequence, inner or 0}, "|")))
end

local function valid_surface(value)
  if type(value) ~= "table" or type(value.namespace) ~= "string"
    or not value.namespace:match("^harmony%-") or type(value.screen) ~= "string"
    or type(value.rects) ~= "table" or #value.rects > 32 then return false end
  for _, box in ipairs(value.rects) do if not rect(box) then return false end end
  return true
end

local function valid_blockers(value)
  if type(value) ~= "table" then return false end
  local count = 0
  for name, condition in pairs(value) do
    count = count + 1
    if count > 8 or type(name) ~= "string" or #name > 96
      or (condition ~= "mapped" and condition ~= "under-pointer") then return false end
  end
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
    if not finite(value.pid) or not valid_blockers(value.blockedBy)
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

local function record_layer(by_pid, layer)
  local name = layer.namespace
  if not layer.pid or not name:match("^harmony%-") then return end
  local by_namespace = by_pid[layer.pid] or {}
  by_pid[layer.pid] = by_namespace
  local by_screen = by_namespace[name] or {}
  by_namespace[name] = by_screen
  local screen = layer.monitor and layer.monitor.name
  -- Keep the namespace even without a screen so this still counts as mapped.
  -- False means ambiguous, and stays false if another matching layer appears.
  if screen then
    if by_screen[screen] == nil then
      by_screen[screen] = layer
    else
      by_screen[screen] = false
    end
  end
end

local function classify(value, by_namespace, point)
  -- Unknown/retired native surfaces must never dismiss a successor.
  local local_points = {}
  for _, surface in ipairs(value.surfaces) do
    local by_screen = by_namespace[surface.namespace]
    local native = by_screen and by_screen[surface.screen]
    if #surface.rects == 0 or not native or not finite(native.x)
      or not finite(native.y) then return nil end
    if local_points[native] then return nil end
    -- Hyprland's layer origin is already layout-global. No monitor offset or
    -- scale conversion: only the registered mask is local to the layer.
    local_points[native] = {x = point.x - native.x, y = point.y - native.y}
  end
  -- Exactly one innermost layer gets this press. A menu remains open for its
  -- own inside clicks; outside closes only that layer, never its parent too.
  local inner = value.inner[1]
  if inner then
    local by_screen = by_namespace[inner.surface.namespace]
    local local_point = by_screen and local_points[by_screen[inner.surface.screen]]
    if not local_point or contains(inner.rect, local_point.x, local_point.y) then return nil end
    return 1
  end
  for _, surface in ipairs(value.surfaces) do
    local local_point = local_points[by_namespace[surface.namespace][surface.screen]]
    for _, box in ipairs(surface.rects) do
      if contains(box, local_point.x, local_point.y) then return nil end
    end
  end
  return 0
end

local function press()
  if next(registrations) == nil then return end
  local layers = hl.get_layers()
  local point = hl.get_cursor_pos()
  if not point or not finite(point.x) or not finite(point.y) then return end
  local mapped_names, pointer_names = {}, {}
  local by_pid = {}
  for _, layer in ipairs(layers) do
    if layer.mapped and type(layer.namespace) == "string" then
      local name = layer.namespace
      record_layer(by_pid, layer)
      mapped_names[name] = true
      if finite(layer.x) and finite(layer.y) and finite(layer.w) and finite(layer.h)
        and contains(layer, point.x, point.y) then pointer_names[name] = true end
    end
  end
  sequence = sequence + 1
  for id, value in pairs(registrations) do
    local by_namespace = by_pid[value.pid] or {}
    local mapped = false
    for _, surface in ipairs(value.surfaces) do
      if by_namespace[surface.namespace] then
        mapped = true
        break
      end
    end
    -- Process crashes have no unregister callback. Retire their observations
    -- from compositor facts, not leases, polling, or a growing stale registry.
    if not mapped then
      retire(id)
    else
      local blocked = false
      for name, condition in pairs(value.blockedBy) do
        local names = condition == "mapped" and mapped_names or pointer_names
        if names[name] then
          blocked = true
          break
        end
      end
      if not blocked then
        local inner = classify(value, by_namespace, point)
        if inner ~= nil then emit(value, "press", inner) end
      end
    end
  end
end

-- Ordinary press, not click/release/drag bindings. Existing consuming bindings,
-- inhibitors, session locks and input capture continue to win as before.
for _, button in ipairs({272, 273, 274}) do
  hl.bind("mouse:" .. button, press, {
    non_consuming = true, ignore_mods = true, transparent = true,
    description = "Observe Harmony outside presses",
  })
end
harmony_outside = M
hl.dispatch(hl.dsp.event("harmony-outside-v1|reset"))

return M
