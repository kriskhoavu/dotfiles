local wezterm = require 'wezterm'

local M = {}

M.HOME = wezterm.home_dir

-- Resolve binary paths at startup — WezTerm GUI inherits a minimal PATH
local function find_bin(name)
  for _, dir in ipairs { "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin" } do
    local f = io.open(dir .. "/" .. name, "r")
    if f then f:close(); return dir .. "/" .. name end
  end
  return name
end

M.GIT  = find_bin("git")
M.TMUX = find_bin("tmux")

function M.short_path(path)
  local rel = path:gsub("^" .. M.HOME .. "/?", "")
  if rel == "" then return "~" end
  local parent, leaf = rel:match("([^/]+)/([^/]+)$")
  return parent and (parent .. "/" .. leaf) or ("~/" .. rel)
end

local function read_file(file)
  local f = io.open(file, "r")
  if not f then return nil end
  local text = f:read("*a")
  f:close()
  return text
end

local function file_size(file)
  local f = io.open(file, "r")
  if not f then return 0 end
  local size = f:seek("end")
  f:close()
  return size or 0
end

-- The git dir and common dir for path, or nil outside a repo. Worktrees keep
-- HEAD in their own git dir and refs in the main repo's.
local function find_git_dirs(path)
  local dir = path
  while dir and dir ~= "" do
    if read_file(dir .. "/.git/HEAD") then
      return dir .. "/.git", dir .. "/.git"
    end
    local link = read_file(dir .. "/.git")
    local git_dir = link and link:match("^gitdir: (.-)%s*$")
    if git_dir then
      if not git_dir:match("^/") then git_dir = dir .. "/" .. git_dir end
      local common = read_file(git_dir .. "/commondir")
      common = common and common:gsub("%s+$", "")
      if common and not common:match("^/") then common = git_dir .. "/" .. common end
      return git_dir, common or git_dir
    end
    dir = dir:match("^(.*)/[^/]*$")
  end
end

-- Changes whenever HEAD, the branch or its origin copy moves. Read from files:
-- no process. Packed refs count by file size.
local function repo_state(path)
  local git_dir, common = find_git_dirs(path)
  if not git_dir then return "none" end
  local head = read_file(git_dir .. "/HEAD") or ""
  local branch = head:match("^ref: refs/heads/(.-)%s*$")
  if not branch then return "detached" end
  return table.concat({
    head,
    read_file(common .. "/refs/heads/" .. branch) or "",
    read_file(common .. "/refs/remotes/origin/" .. branch) or "",
    file_size(common .. "/packed-refs"),
  }, "|")
end

local branch_cache = {}   -- path → { result, state, time }
-- Upper bound for changes repo_state cannot see (an upstream not on origin).
local BRANCH_MAX_AGE = 60 -- seconds

-- { name, ahead, behind, upstream } for the branch at path, or nil outside a
-- branch. ahead/behind compare with the upstream as of the last fetch.
-- git runs only when the repo state changes: this runs on WezTerm's UI thread,
-- and each spawn (46 ms, more when Sophos scans it) freezes the window.
function M.git_branch(path)
  local now   = os.time()
  local state = repo_state(path)
  local entry = branch_cache[path]
  if entry and entry.state == state and (now - entry.time) < BRANCH_MAX_AGE then
    return entry.result
  end
  if state == "none" or state == "detached" then
    branch_cache[path] = { result = nil, state = state, time = now }
    return nil
  end

  -- --points-at HEAD keeps the list (and its ahead/behind counting) to the
  -- branches at this commit; "*" marks the checked-out one.
  -- pcall: the spawn raises when path no longer exists, which aborted the
  -- whole status update.
  local called, ok, out = pcall(wezterm.run_child_process, {
    M.GIT, "-C", path, "for-each-ref", "--points-at", "HEAD",
    "--format=%(HEAD)|%(refname:short)|%(upstream)|%(upstream:track,nobracket)", "refs/heads/",
  })
  local result = nil
  for line in ((called and ok and out) or ""):gmatch("[^\n]+") do
    local head, name, upstream, track = line:match("^(.)|([^|]*)|([^|]*)|(.*)$")
    if head == "*" then
      result = {
        name = name,
        -- "gone": the upstream was deleted, so treat the branch as never pushed.
        upstream = upstream ~= "" and track ~= "gone",
        ahead = tonumber(track:match("ahead (%d+)")) or 0,
        behind = tonumber(track:match("behind (%d+)")) or 0,
      }
      break
    end
  end

  branch_cache[path] = { result = result, state = state, time = now }
  return result
end

return M
