-- Loaded explicitly from the user's Hyprland Lua config. No exec, polling,
-- synthetic events, or input consumption. All rectangles are logical pixels.
local M = {}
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
  if not native or not finite(native.monitor.x) or not finite(native.monitor.y) then return nil end
  -- Lua LayerSurface.x/y expose m_geometry, which is monitor-local in 0.56.2
  -- (desktop/view/LayerSurface.cpp). Cursor coordinates are layout-global.
  return contains(box, point.x - native.monitor.x - native.x,
    point.y - native.monitor.y - native.y)
end

local function classify(value, layers, point)
  -- Unknown/retired native surfaces must never dismiss a successor.
  local resolved = {}
  for _, surface in ipairs(value.surfaces) do
    local native = native_surface(value, surface, layers)
    if #surface.rects == 0 or not native or not finite(native.monitor.x)
      or not finite(native.monitor.y) then return nil end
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
        or name:match("^harmony%-reminder") ~= nil or name == "harmony-capture"
      if name == "harmony-panel" and layer.monitor
        and finite(layer.monitor.x) and finite(layer.monitor.y)
        and contains({x = layer.x + layer.monitor.x, y = layer.y + layer.monitor.y,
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
return M
