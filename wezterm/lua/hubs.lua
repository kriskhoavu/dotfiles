local wezterm = require 'wezterm'

-- Full-tab hubs, a list on the left and a live view on the right:
--   Ctrl+Cmd+A  agents   (scripts/ai-sessions.sh)
--   Ctrl+Cmd+O  overmind (scripts/overmind-hub.sh)
-- The key opens a hub, switches to it, or closes it and returns to the tab it
-- was opened from. A hub's list pane is recognised by its title.
local M = {}

M.WEZTERM = wezterm.executable_dir .. "/wezterm"

local titles = {}   -- every hub's list-pane title, for nav()

-- A tool tab's pane title is nvim's, so match the tab title as well.
local function hub_tab(window, title)
  for _, tab in ipairs(window:mux_window():tabs()) do
    if tab:get_title() == title then return tab end
    for _, p in ipairs(tab:panes()) do
      if p:get_title() == title then return tab end
    end
  end
end

local function tab_by_id(window, id)
  for _, tab in ipairs(window:mux_window():tabs()) do
    if tab:tab_id() == id then return tab end
  end
end

-- The toggle for a hub tab. `spawn(pane)` returns spawn_tab's options for
-- the pane the key was pressed in; the hub's list pane sets `title`.
-- `single` hubs have one pane, so nav() leaves their keys alone.
local function hub(spawn, title, single)
  if not single then titles[title] = true end
  local return_tab = nil   -- tab_id to go back to when the hub closes

  return wezterm.action_callback(function(window, pane)
    local found = hub_tab(window, title)
    local here = pane:tab()

    if found and found:tab_id() == here:tab_id() then
      -- activate first: closing the active tab makes WezTerm pick a neighbour
      local back = return_tab and tab_by_id(window, return_tab)
      if back then back:activate() end
      for _, p in ipairs(found:panes()) do
        wezterm.run_child_process { M.WEZTERM, "cli", "kill-pane", "--pane-id", tostring(p:pane_id()) }
      end
      return_tab = nil
      return
    end

    if found then
      found:activate()
      return
    end

    return_tab = here:tab_id()
    local opts = spawn(pane)
    opts.set_environment_variables = opts.set_environment_variables or {}
    opts.set_environment_variables.HUB_RETURN_TAB = tostring(return_tab)
    local tab = window:mux_window():spawn_tab(opts)
    tab:set_title(title)   -- what format-tab-title checks
  end)
end

M.AGENTS_TITLE   = "ai-sessions"
M.OVERMIND_TITLE = "overmind"
local function script(path)
  return function() return { args = { path, "hub" } } end
end
M.agents   = hub(script(wezterm.config_dir .. "/scripts/ai-sessions.sh"), M.AGENTS_TITLE)
M.overmind = hub(script(wezterm.config_dir .. "/scripts/overmind-hub.sh"), M.OVERMIND_TITLE)

-- Ctrl+Cmd+2/3/4: nvim's \2 Diffview, \3 lazygit, \4 org git in a tab of
-- their own, in the current pane's folder. nvim quits when the tool closes
-- (nvim/lua/features/tool-tab.lua). A login shell gives nvim the full PATH.
local function tool(digit)
  return function(pane)
    local url = pane:get_current_working_dir()
    return {
      args = { os.getenv("SHELL") or "/bin/zsh", "-lic", "exec nvim" },
      cwd = url and url.file_path or nil,
      set_environment_variables = { NVIM_TOOL_TAB = digit },
    }
  end
end
-- ipairs, not pairs: action_callback ids follow creation order, and pairs'
-- order changes between config evaluations, which swapped the keys.
M.tools = {}
for _, t in ipairs { { "2", "diffview" }, { "3", "lazygit" }, { "4", "org git" } } do
  M.tools[t[1]] = hub(tool(t[1]), t[2], true)
end

-- Ctrl+H / Ctrl+L: hop between list and view inside a hub, plain keys elsewhere.
function M.nav(key)
  return wezterm.action_callback(function(window, pane)
    local tab = pane:tab()
    local list, other
    for _, p in ipairs(tab:panes()) do
      if titles[p:get_title()] then list = p else other = p end
    end
    if list and other then
      local target = (key == "l") and other or list
      if target:pane_id() ~= pane:pane_id() then target:activate() end
      return
    end
    window:perform_action(wezterm.action.SendKey { key = key, mods = "CTRL" }, pane)
  end)
end

return M
