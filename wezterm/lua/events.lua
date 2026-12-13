local wezterm = require 'wezterm'
local h       = require 'lua.helpers'
local palette = require 'lua.palette'

local pane_cwd   = {}   -- pane_id → path
local tmux_panes = {}   -- pane_id → { is_tmux, path, time }
-- zsh (via passthrough) and the tmux hooks send OSC 7 on every prompt and switch;
-- the tmux query only corrects a prompt from an inactive split.
local TMUX_CHECK_TTL = 30 -- seconds

-- Hub tabs (lua/hubs.lua) are titled when spawned.
local hubs = require('lua.hubs')

local function styled(tab, text)
  local p = palette.current()
  if tab.is_active then
    return { { Attribute = { Intensity = "Bold" } }, { Foreground = { Color = p.active_tab_fg } }, { Text = text } }
  end
  return { { Foreground = { Color = p.inactive_tab_fg } }, { Text = text } }
end

-- Tab title: fixed 10px padding on each side.
wezterm.on("format-tab-title", function(tab)
  local pane = tab.active_pane
  if tab.tab_title == hubs.AGENTS_TITLE then
    return styled(tab, string.format("   %d  󰚩 AGENTS   ", tab.tab_index + 1))
  end
  if tab.tab_title == hubs.OVERMIND_TITLE then
    return styled(tab, string.format("   %d  󰒋 OVERMIND   ", tab.tab_index + 1))
  end
  -- Always prefer the pane's live cwd; fall back to cache only if unavailable
  local path
  if pane.current_working_dir then
    path = pane.current_working_dir.file_path or tostring(pane.current_working_dir)
    path = path:gsub("/$", "")
    -- Update cache so other events stay consistent
    pane_cwd[pane.pane_id] = path
  else
    path = pane_cwd[pane.pane_id]
  end
  local PAD     = "   "
  return styled(tab, string.format("%s%d  %s%s", PAD, tab.tab_index + 1, path and h.short_path(path) or pane.title, PAD))
end)

-- Right status: cwd tracking + git branch
wezterm.on("update-right-status", function(window, pane)
  local pid  = pane:pane_id()

  local path

  local cwd = pane:get_current_working_dir()
  if cwd then path = (cwd.file_path or tostring(cwd)):gsub("/$", "") end

  -- tmux detection and its cwd query each cost a process: once per TMUX_CHECK_TTL.
  -- -c targets this pane's own client; untargeted, tmux answers for the last one used.
  local now = os.time()
  local t = tmux_panes[pid]
  -- A new OSC 7 path (tmux hooks send one on session/window/pane switch) also
  -- forces a refresh, or the cached tmux path would hide it for up to 5 s.
  if not t or (now - t.time) >= TMUX_CHECK_TTL or t.osc ~= path then
    local proc = pane:get_foreground_process_info()
    t = { is_tmux = proc and proc.name and proc.name:match("^tmux") and true or false, time = now, osc = path }
    if t.is_tmux then
      local ok, out = wezterm.run_child_process { h.TMUX, "display-message", "-c", pane:get_tty_name() or "", "-p", "#{pane_current_path}" }
      local p = ok and out and out:gsub("%s+$", "")
      if p and p ~= "" and p ~= "/" then t.path = p end
    end
    tmux_panes[pid] = t
  end
  if t.is_tmux and t.path then path = t.path end

  if path then pane_cwd[pid] = path end
  path = path or pane_cwd[pid]
  if not path then window:set_right_status(""); return end

  local branch = h.git_branch(path)
  if not branch then window:set_right_status(""); return end

  local p = palette.current()
  local cells = { { Text = "  " } }
  -- ↑ commits not pushed, ↓ commits not pulled; "↑ new" for a branch never
  -- pushed. Left of the branch, so the branch name stays in one place.
  local sync = {}
  if not branch.upstream then
    sync[#sync + 1] = "↑ new"
  else
    if branch.ahead > 0 then sync[#sync + 1] = "↑" .. branch.ahead end
    if branch.behind > 0 then sync[#sync + 1] = "↓" .. branch.behind end
  end
  if #sync > 0 then
    cells[#cells + 1] = { Foreground = { Color = p.sync } }
    cells[#cells + 1] = { Text = table.concat(sync, " ") .. " " }
  end
  cells[#cells + 1] = { Foreground = { Color = p.accent } }
  cells[#cells + 1] = { Text = " " .. branch.name .. "  " }
  window:set_right_status(wezterm.format(cells))
end)
