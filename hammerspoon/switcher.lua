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
  { key = "5", name = "Ghostty", bundleID = "com.mitchellh.ghostty" },
}

-- Screen numbers in the split action, by name. Screens not listed follow, left to right.
local SCREEN_ORDER = { "DELL", "S27B80P" }

local WIDTH, HEIGHT = 560, 640

local pinnedSet = {}
for _, pin in ipairs(PINNED) do
  pinnedSet[pin.bundleID] = true
end

local view = nil
local viewWindow = nil -- view:hswindow(), cached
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

-- Everything the page shows, in one scan. Walks each Dock app's own windows:
-- hs.window.orderedWindows() asks every process, agents included, and took
-- 75-150 ms on the main thread, right when the first keys arrive.
-- Icons go in `icons` by bundleID, each only once per page load (see send()).
local function snapshot()
  local rows, apps, icons, running = {}, {}, {}, {}

  for _, app in ipairs(hs.application.runningApplications()) do
    if windows.isUserApp(app) then
      local bundleID = app:bundleID()
      if bundleID then
        running[bundleID] = true
        icons[bundleID] = true
        local own = {}
        for _, window in ipairs(app:allWindows()) do
          if windows.isSelectableWindow(window) then
            table.insert(own, window)
          end
        end
        local name = app:name()
        if #own > 0 then
          local main = app:mainWindow()
          table.insert(apps, { bundleID = bundleID, name = name, windows = #own, windowID = (main or own[1]):id() })
          if not pinnedSet[bundleID] then
            for _, window in ipairs(own) do
              local title = window:title()
              table.insert(rows, {
                windowID = window:id(),
                bundleID = bundleID,
                app = name,
                title = title ~= "" and title or "Untitled window",
              })
            end
          end
        elseif not pinnedSet[bundleID] then
          -- A true fullscreen window can hide from the Accessibility API: keep its app reachable.
          table.insert(rows, { bundleID = bundleID, app = name, title = "Fullscreen or no window" })
        end
      end
    end
  end

  table.sort(rows, function(a, b)
    return (a.app .. a.title):lower() < (b.app .. b.title):lower()
  end)
  table.sort(apps, function(a, b)
    return a.name:lower() < b.name:lower()
  end)

  local windowCount = {}
  for _, app in ipairs(apps) do
    windowCount[app.bundleID] = app.windows
  end
  local pinned = {}
  for _, pin in ipairs(PINNED) do
    icons[pin.bundleID] = true
    table.insert(pinned, {
      key = pin.key,
      name = pin.name,
      bundleID = pin.bundleID,
      windows = windowCount[pin.bundleID] or 0,
      running = running[pin.bundleID] == true,
    })
  end

  local screens = {}
  for index, screen in ipairs(orderedScreens()) do
    table.insert(screens, { index = index, name = screen:name() })
  end

  return { theme = theme(), pinned = pinned, windows = rows, apps = apps, screens = screens, icons = icons }
end

-- Icons the loaded page already has, and the last data it got.
local sentIcons, lastSent = {}, nil

-- Sends `data` to the page function `fn`. Icons it already has stay out (each
-- is ~10 KB), and an update with nothing new is skipped.
local function send(fn, data)
  if view == nil then
    return
  end
  local icons = {}
  for bundleID in pairs(data.icons) do
    if not sentIcons[bundleID] then
      icons[bundleID] = windows.iconURL(bundleID) or false
      sentIcons[bundleID] = true
    end
  end
  local payload = {}
  for key, value in pairs(data) do
    payload[key] = value
  end
  payload.icons = icons
  local json = hs.json.encode(payload)
  if fn == "update" and next(icons) == nil and json == lastSent then
    return
  end
  lastSent = json
  view:evaluateJavaScript(fn .. "(" .. json .. ")")
end

local function refresh()
  cached = snapshot()
  send("update", cached)
end

-- A scan blocks the main thread for 30-120 ms, and keys typed meanwhile lag.
-- So the page opens with the last scan, and the fresh one waits for a 0.3 s
-- pause in typing. Another scan after the page hides keeps the next open fresh.
local pendingRefresh = hs.timer.delayed.new(0.3, refresh)
local afterHide = nil

local function hide()
  if view and view:isVisible() then
    view:hide()
    pendingRefresh:stop()
    if afterHide then
      afterHide:stop()
    end
    afterHide = hs.timer.doAfter(0.5, function()
      cached = snapshot()
    end)
  end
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
  typing = function()
    if pendingRefresh:running() then
      pendingRefresh:start()
    end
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
  sentIcons, lastSent, viewWindow = {}, nil, nil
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
  send("open", cached or snapshot())
  view:frame(position()):show():bringToFront(true)
  -- Hammerspoon must be the active app, or keys go nowhere. Once more after the
  -- window server has ordered the panel in: the first focus can miss.
  -- view:hswindow() scans every window (~90 ms): look it up once.
  local function takeKeys()
    viewWindow = viewWindow or view:hswindow()
    local window = viewWindow
    if window then
      hs.focus()
      window:focus()
    end
  end
  takeKeys()
  hs.timer.doAfter(0.05, takeKeys)
  pendingRefresh:start()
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
