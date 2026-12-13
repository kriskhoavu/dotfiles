-- Cmd-Shift-Space: pinned app tiles, a searchable window list, and actions
-- behind ">" (split two apps side by side). The page is switcher.html.

local windows = require("windows")
local stageSplit = require("stage-split")

local M = {}

-- Cmd-<key> opens or focuses the app, running or not. Pinned apps show only
-- as their tile, not again in the window list.
local PINNED = {
  { key = "1", name = "WezTerm", bundleID = "com.github.wez.wezterm" },
  { key = "2", name = "Chrome", bundleID = "com.google.Chrome" },
  { key = "3", name = "Safari", bundleID = "com.apple.Safari" },
  { key = "4", name = "Claude", bundleID = "com.anthropic.claudefordesktop" },
}

-- Screen numbers in the split action, by name. Screens not listed follow, left to right.
local SCREEN_ORDER = { "DELL", "S27B80P" }

local WIDTH, HEIGHT = 560, 640

local pinnedSet = {}
for _, pin in ipairs(PINNED) do
  pinnedSet[pin.bundleID] = true
end

local view = nil
local cached = nil
local previousWindow, previousApp = nil, nil

local function theme()
  local file = io.open(os.getenv("HOME") .. "/.config/kris-theme", "r")
  local value = file and file:read("*l")
  if file then
    file:close()
  end
  return value == "light" and "light" or "dark"
end

local function orderedScreens()
  local screens = hs.screen.allScreens()
  table.sort(screens, function(a, b)
    return a:fullFrame().x < b:fullFrame().x
  end)
  local result, used = {}, {}
  for _, name in ipairs(SCREEN_ORDER) do
    for _, screen in ipairs(screens) do
      if not used[screen:id()] and screen:name():find(name, 1, true) then
        table.insert(result, screen)
        used[screen:id()] = true
      end
    end
  end
  for _, screen in ipairs(screens) do
    if not used[screen:id()] then
      table.insert(result, screen)
    end
  end
  return result
end

-- Everything the page shows, in one scan.
local function snapshot()
  local rows, apps, appOrder = {}, {}, {}

  for _, window in ipairs(hs.window.orderedWindows()) do
    local app = window:application()
    local bundleID = app and app:bundleID()
    if bundleID and windows.isUserApp(app) and windows.isSelectableWindow(window) then
      if apps[bundleID] == nil then
        apps[bundleID] = { bundleID = bundleID, name = app:name(), icon = windows.iconURL(bundleID), windows = 0, windowID = window:id() }
        table.insert(appOrder, bundleID)
      end
      apps[bundleID].windows = apps[bundleID].windows + 1
      if not pinnedSet[bundleID] then
        local title = window:title()
        table.insert(rows, {
          windowID = window:id(),
          bundleID = bundleID,
          app = app:name(),
          title = title ~= "" and title or "Untitled window",
          icon = windows.iconURL(bundleID),
        })
      end
    end
  end

  -- A true fullscreen window can hide from the Accessibility API: keep its app reachable.
  for _, app in ipairs(hs.application.runningApplications()) do
    local bundleID = app:bundleID()
    if bundleID and windows.isUserApp(app) and apps[bundleID] == nil and not pinnedSet[bundleID] then
      table.insert(rows, { bundleID = bundleID, app = app:name(), title = "Fullscreen or no window", icon = windows.iconURL(bundleID) })
    end
  end

  table.sort(rows, function(a, b)
    return (a.app .. a.title):lower() < (b.app .. b.title):lower()
  end)

  local pinned = {}
  for _, pin in ipairs(PINNED) do
    local app = apps[pin.bundleID]
    table.insert(pinned, {
      key = pin.key,
      name = pin.name,
      bundleID = pin.bundleID,
      icon = windows.iconURL(pin.bundleID),
      windows = app and app.windows or 0,
      running = hs.application.get(pin.bundleID) ~= nil,
    })
  end

  local runningApps = {}
  for _, bundleID in ipairs(appOrder) do
    table.insert(runningApps, apps[bundleID])
  end
  table.sort(runningApps, function(a, b)
    return a.name:lower() < b.name:lower()
  end)

  local screens = {}
  for index, screen in ipairs(orderedScreens()) do
    table.insert(screens, { index = index, name = screen:name() })
  end

  return { theme = theme(), pinned = pinned, windows = rows, apps = runningApps, screens = screens }
end

local function call(fn, payload)
  if view then
    view:evaluateJavaScript(fn .. "(" .. hs.json.encode(payload or {}) .. ")")
  end
end

local function hide()
  if view and view:isVisible() then
    view:hide()
  end
end

local function refresh()
  cached = snapshot()
  call("update", cached)
end

local handlers = {
  focusWindow = function(msg)
    hide()
    local window = msg.windowID and hs.window.get(msg.windowID)
    if window then
      window:focus()
    elseif msg.bundleID then
      hs.application.launchOrFocusByBundleID(msg.bundleID)
    end
  end,
  openApp = function(msg)
    hide()
    if not hs.application.launchOrFocusByBundleID(msg.bundleID) then
      hs.alert.show("Could not open " .. msg.bundleID)
    end
  end,
  forceQuit = function(msg)
    local app = hs.application.get(msg.bundleID)
    if app then
      local name = app:name()
      app:kill9()
      hs.alert.show("Force quit " .. name, 0.7)
      hs.timer.doAfter(0.15, refresh)
    end
  end,
  split = function(msg)
    hide()
    stageSplit.sideBySide(msg.left, msg.right, orderedScreens()[msg.screen])
  end,
  close = function()
    hide()
    if previousWindow and previousWindow:application() then
      previousWindow:focus()
    elseif previousApp then
      previousApp:activate()
    end
  end,
}

local function build()
  local content = hs.webview.usercontent.new("hs")
  content:setCallback(function(message)
    local body = message.body
    local handler = type(body) == "table" and handlers[body.action]
    if handler then
      handler(body)
    end
  end)

  local page = hs.configdir .. "/switcher.html"
  view = hs.webview
    .new({ x = 0, y = 0, w = WIDTH, h = HEIGHT }, { developerExtrasEnabled = false }, content)
    :windowStyle({ "borderless" })
    :transparent(true)
    :allowTextEntry(true)
    :shadow(false)
    :level(hs.drawing.windowLevels.modalPanel)
    :behaviorAsLabels({ "canJoinAllSpaces", "transient" })
    :windowCallback(function(action, _, state)
      if action == "focusChange" and state == false then
        hide()
      end
    end)
    :url("file://" .. page)
end

-- Top centre of the left-most screen, where the old chooser opened.
local function position()
  local target = nil
  for _, screen in ipairs(hs.screen.allScreens()) do
    if target == nil or screen:fullFrame().x < target:fullFrame().x then
      target = screen
    end
  end
  local frame = target:fullFrame()
  return { x = frame.x + (frame.w - WIDTH) / 2, y = frame.y + frame.h * 0.16, w = WIDTH, h = HEIGHT }
end

function M.show()
  if view == nil then
    build()
  end
  -- Where Esc returns to. Not Hammerspoon itself: hs.focus() runs below.
  local front = hs.application.frontmostApplication()
  if front and front:bundleID() ~= hs.processInfo.bundleID then
    previousApp = front
    previousWindow = front:focusedWindow()
  end
  call("open", cached or snapshot())
  view:frame(position()):show():bringToFront(true)
  -- Hammerspoon must be the active app, or keys go nowhere. Once more after the
  -- window server has ordered the panel in: the first focus can miss.
  local function takeKeys()
    local window = view:hswindow()
    if window then
      hs.focus()
      window:focus()
    end
  end
  takeKeys()
  hs.timer.doAfter(0.05, takeKeys)
  -- Show the last scan at once, then the fresh one.
  hs.timer.doAfter(0, refresh)
end

-- Builds the page and the first scan before the first Cmd-Shift-Space.
function M.prewarm()
  for _, pin in ipairs(PINNED) do
    windows.iconURL(pin.bundleID)
  end
  if view == nil then
    build()
  end
  cached = snapshot()
end

return M
