local wezterm = require 'wezterm'
local act     = wezterm.action
local h       = require 'lua.helpers'
local hubs    = require 'lua.hubs'

return function(config)
  -- Option treated as Alt (matching iTerm2 "Treat Option as Alt")
  config.send_composed_key_when_left_alt_is_pressed  = false
  config.send_composed_key_when_right_alt_is_pressed = false

  config.keys = {
    { key = "LeftArrow",  mods = "OPT",       action = act.SendString("\x1bb") },    -- Option+Left  → word back
    { key = "RightArrow", mods = "OPT",       action = act.SendString("\x1bf") },    -- Option+Right → word fwd
    { key = "Enter",      mods = "OPT",       action = act.SendString("\x1b\r") },   -- Option+Enter → Alt+Enter
    { key = "d",          mods = "CTRL|CMD|SHIFT", action = act.SendString("\\sd") }, -- Ctrl+Cmd+Shift+D → nvim <leader>sd
    -- Leader chords start with <C-\><C-n>, not ESC, to work from insert/terminal
    -- mode; a bare ESC fires nvim's <esc> maps (closed Diffview, then reopened it).
    { key = "1",          mods = "CTRL",      action = act.SendString("\x1c\x0e\\1") }, -- Ctrl+1 → nvim <leader>1
    { key = "2",          mods = "CTRL",      action = act.SendString("\x1c\x0e\\2") }, -- Ctrl+2 → nvim <leader>2
    { key = "3",          mods = "CTRL",      action = act.SendString("\x1c\x0e\\3") }, -- Ctrl+3 → nvim <leader>3
    { key = "9",          mods = "CTRL",      action = act.SendString("\x1c\x0e\\9") }, -- Ctrl+9 → nvim <leader>9
    { key = "t",          mods = "CMD",        action = act.SpawnCommandInNewTab { cwd = h.HOME } },
    -- Pane management. New panes inherit the active pane's working directory.
    { key = "Enter",      mods = "CMD|SHIFT",  action = act.SplitPane { direction = "Right" } },
    { key = "Enter",      mods = "CMD|OPT",    action = act.SplitPane { direction = "Down" } },
    { key = "LeftArrow",  mods = "CTRL|CMD",   action = act.ActivatePaneDirection "Left" },
    { key = "RightArrow", mods = "CTRL|CMD",   action = act.ActivatePaneDirection "Right" },
    { key = "UpArrow",    mods = "CTRL|CMD",   action = act.ActivatePaneDirection "Up" },
    { key = "DownArrow",  mods = "CTRL|CMD",   action = act.ActivatePaneDirection "Down" },
    { key = "LeftArrow",  mods = "CTRL|CMD|SHIFT", action = act.AdjustPaneSize { "Left", 5 } },
    { key = "RightArrow", mods = "CTRL|CMD|SHIFT", action = act.AdjustPaneSize { "Right", 5 } },
    { key = "UpArrow",    mods = "CTRL|CMD|SHIFT", action = act.AdjustPaneSize { "Up", 5 } },
    { key = "DownArrow",  mods = "CTRL|CMD|SHIFT", action = act.AdjustPaneSize { "Down", 5 } },
    { key = "r",          mods = "CTRL|CMD",   action = act.RotatePanes "Clockwise" },
    { key = "f",          mods = "CTRL|CMD",   action = act.ToggleFullScreen },          -- macOS-standard fullscreen
    { key = "a",          mods = "CTRL|CMD",   action = hubs.agents },   -- Ctrl+Cmd+A → AI agents hub
    { key = "o",          mods = "CTRL|CMD",   action = hubs.overmind }, -- Ctrl+Cmd+O → overmind hub
    { key = "2",          mods = "CTRL|CMD",   action = hubs.tools["2"] }, -- Ctrl+Cmd+2 → Diffview tab
    { key = "3",          mods = "CTRL|CMD",   action = hubs.tools["3"] }, -- Ctrl+Cmd+3 → lazygit tab
    { key = "4",          mods = "CTRL|CMD",   action = hubs.tools["4"] }, -- Ctrl+Cmd+4 → org git tab
    { key = "h",          mods = "CTRL",       action = hubs.nav("h") }, -- in a hub: list; elsewhere plain Ctrl+H
    { key = "l",          mods = "CTRL",       action = hubs.nav("l") }, -- in a hub: view; elsewhere plain Ctrl+L
    { key = "1",          mods = "CMD",       action = act.ActivateTab(0) },            -- Cmd+1 → tab 1
    { key = "2",          mods = "CMD",       action = act.ActivateTab(1) },            -- Cmd+2 → tab 2
    { key = "3",          mods = "CMD",       action = act.ActivateTab(2) },            -- Cmd+3 → tab 3
    { key = "4",          mods = "CMD",       action = act.ActivateTab(3) },            -- Cmd+4 → tab 4
    { key = "5",          mods = "CMD",       action = act.ActivateTab(4) },            -- Cmd+5 → tab 5
    { key = "6",          mods = "CMD",       action = act.ActivateTab(5) },            -- Cmd+6 → tab 6
    { key = "7",          mods = "CMD",       action = act.ActivateTab(6) },            -- Cmd+7 → tab 7
    { key = "8",          mods = "CMD",       action = act.ActivateTab(7) },            -- Cmd+8 → tab 8
    { key = "9",          mods = "CMD",       action = act.ActivateTab(-1) },           -- Cmd+9 → last tab
    { key = "c",          mods = "CTRL",       action = wezterm.action_callback(function(window, pane)
      local sel = window:get_selection_text_for_pane(pane)
      if sel and sel ~= "" then
        window:perform_action(act.CopyTo("Clipboard"), pane)
      else
        window:perform_action(act.SendKey { key = "c", mods = "CTRL" }, pane)
      end
    end) },
  }

  -- Ctrl+Option+<digit> -> tab n in nvim's floats (\4, \?). No control code
  -- exists, so send CSI-u: ESC [ <codepoint> ; 7 u (7 = 1 + alt 2 + ctrl 4).
  -- tmux re-encodes it for the pane (needs extended-keys); nvim reads <C-M-digit>.
  for digit = 0, 9 do
    table.insert(config.keys, {
      key = tostring(digit),
      mods = "CTRL|OPT",
      action = act.SendString("\x1b[" .. (48 + digit) .. ";7u"),
    })
  end
end
