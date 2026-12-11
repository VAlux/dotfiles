-- Rex configuration: https://www.superlogical.com/rex/docs/customize/config
-- Run "rex config reload" after changing it.
--
-- A shortcut recorded in the Rex app's own settings wins over one made here.

-- Quick terminal and floating pane
rex.bind("ctrl+shift+enter", "client.quick_terminal.toggle")
rex.bind("ctrl+alt+shift+enter", "pane.new_floating")

-- Vim keys for panes, in place of the default arrow keys:
-- alt to move the focus, alt+shift+cmd to move the pane.
local directions = { h = "left", j = "down", k = "up", l = "right" }
for key, direction in pairs(directions) do
  rex.unbind("alt+cmd+" .. direction, "pane.focus." .. direction)
  rex.bind("alt+" .. key, "pane.focus." .. direction)

  rex.unbind("alt+shift+cmd+" .. direction, "pane.move." .. direction)
  rex.bind("alt+shift+cmd+" .. key, "pane.move." .. direction)
end
