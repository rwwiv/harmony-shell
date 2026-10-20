"""Exercise live Lua callbacks with fake dispatchers, never keyboard input."""

from pathlib import Path
import subprocess
import unittest


class BindingsTests(unittest.TestCase):
    def test_release_order_plain_f9_toggle_and_duplicate_press(self):
        bindings = Path.home() / ".config/hypr/bindings/bindings.lua"
        result = subprocess.run(["lua", "-", str(bindings)], input=r'''
package.preload["bindings.programs"] = function()
  return {main_mod = "SUPER", hyper = "CTRL + ALT + SHIFT + SUPER"}
end
package.preload["bindings.apps"] = function() return {} end
package.preload["bindings.workspaces"] = function() return {} end
local binds, calls, events = {}, {}, {}
hl = {dsp = {
  exec_cmd = function(cmd) return cmd end,
  event = function(text) return function() events[#events + 1] = text end end,
}}
hl.bind = function(keys, action, options)
  if keys:match("F9$") then
    table.insert(binds, {keys = keys, action = action, options = options})
  end
end
hl.dispatch = function(cmd)
  if type(cmd) == "function" then cmd()
  else table.insert(calls, cmd:match(" (%w+)$")) end
end
dofile(arg[1])
assert(#binds == 3)
local function action(bind)
  if type(bind.action) == "function" then bind.action()
  else hl.dispatch(bind.action) end
end
-- These checks mirror handleKeybinds' modifier gate and shadowKeybinds.
local function release(mods, shadowed)
  local bind = binds[2]
  local opts = bind.options
  if (bind.keys == mods .. " + F9" or opts.ignore_mods)
      and (not shadowed or opts.transparent) then action(bind) end
end
assert(not binds[1].options.repeating)
release("", false)
assert(#calls == 0, "plain F9 must not stop dictation")
action(binds[3])
release("CTRL + ALT + SHIFT + SUPER", false)
assert(table.concat(calls, ",") == "toggle", "toggle release must not stop")
action(binds[1])
action(binds[1])
release("", true) -- Super released first, F9 became shadowed.
release("", false)
assert(table.concat(calls, ",") == "toggle,start,stop", "lost or repeated stop")
action(binds[1])
release("SUPER", false) -- F9 released first.
assert(table.concat(calls, ",") == "toggle,start,stop,start,stop")
assert(binds[2].options.release and binds[2].options.non_consuming)
''', text=True, capture_output=True, timeout=3)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
