-- Lets the `hs` command line tool talk to this config (local only).
require("hs.ipc")

-- Cmd-Shift-Space opens the switcher (switcher.lua). Ctrl-Option-Shift-Left/Right
-- pair windows: Rectangle places them, this chooser picks the second one.

local windows = require("windows")
local switcher = require("switcher")

local pairingModifiers = { "ctrl", "alt", "shift" }
local chooserWidthPercent = 32
local pairTargetSide = nil
local pairRequest = 0

local isUserApp = windows.isUserApp
local isSelectableWindow = windows.isSelectableWindow

local function appIcon(app)
  return windows.bundleIcon(app:bundleID())
end

local function rectangleMove(direction)
  hs.urlevent.openURL("rectangle://execute-action?name=" .. direction .. "-half")
end

-- Scanning is the slowest part of opening the chooser, so the last snapshot
-- shows first while a fresh scan runs behind it.
local cachedChoices = nil

local function collectChoices()
  local choices = {}
  local appsWithWindows = {}

  for _, window in ipairs(hs.window.allWindows()) do
    local app = window:application()
    if isUserApp(app) and isSelectableWindow(window) then
      local title = window:title()
      local bundleID = app:bundleID()
      if bundleID ~= nil then
        appsWithWindows[bundleID] = true
      end
      table.insert(choices, {
        text = app:name(),
        subText = title ~= "" and title or "Untitled window",
        image = appIcon(app),
        windowID = window:id(),
        bundleID = bundleID,
      })
    end
  end

  -- A true fullscreen window is not always exposed through the Accessibility
  -- API, so keep those apps reachable with no window object to list.
  for _, app in ipairs(hs.application.runningApplications()) do
    local bundleID = app:bundleID()
    if isUserApp(app) and bundleID ~= nil and not appsWithWindows[bundleID] then
      table.insert(choices, {
        text = app:name(),
        subText = "Fullscreen or unavailable window",
        image = appIcon(app),
        appBundleID = bundleID,
      })
    end
  end

  table.sort(choices, function(a, b)
    return (a.text .. a.subText):lower() < (b.text .. b.subText):lower()
  end)

  cachedChoices = choices
  return choices
end

local function pairChoicesFor(sourceWindowID)
  return function(choices)
    local filtered = {}
    for _, choice in ipairs(choices) do
      if choice.windowID ~= sourceWindowID then
        if choice.appBundleID ~= nil then
          table.insert(filtered, {
            text = choice.text,
            subText = "Fullscreen — exit fullscreen before pairing",
            image = choice.image,
            appBundleID = choice.appBundleID,
          })
        else
          table.insert(filtered, choice)
        end
      end
    end
    return filtered
  end
end

local function usableWindow(windowID)
  local window = windowID and hs.window.get(windowID) or nil
  return window ~= nil and isSelectableWindow(window) and window or nil
end

local function appForChoice(choice)
  if choice == nil then
    return nil
  end

  if choice.appBundleID ~= nil then
    return hs.application.get(choice.appBundleID)
  end

  local window = choice.windowID and hs.window.get(choice.windowID) or nil
  return window and window:application() or nil
end

-- Built once, not in the hotkey callback: that removes its first-use setup.
local pairChooser = hs.chooser.new(function(choice)
  local targetSide = pairTargetSide
  pairTargetSide = nil
  if choice == nil then
    return
  end

  local window = usableWindow(choice.windowID)
  if window == nil and choice.appBundleID ~= nil then
    local app = hs.application.get(choice.appBundleID)
    if app ~= nil then
      app:activate()
      hs.alert.show("Exit fullscreen in " .. app:name() .. ", then pair it")
    else
      hs.alert.show("That app is no longer running")
    end
    return
  end

  if window == nil or not window:focus() then
    hs.alert.show("That window is no longer available")
    return
  end

  -- Let macOS finish moving focus before asking Rectangle to tile the window.
  hs.timer.doAfter(0.08, function()
    rectangleMove(targetSide)
  end)
end)
  :placeholderText("Search an open window to pair")
  :rows(12)
  :width(chooserWidthPercent)

-- With several displays attached, macOS would otherwise pop the chooser on
-- whichever screen currently has focus. Pin it to the left-most one.
local function leftScreenTopLeft()
  local target = nil
  for _, screen in ipairs(hs.screen.allScreens()) do
    if target == nil or screen:fullFrame().x < target:fullFrame().x then
      target = screen
    end
  end
  if target == nil then
    return nil
  end

  -- `hs.chooser:width()` is a percentage of the primary screen, the one it
  -- centres on, so estimate from that or mixed resolutions drift.
  local frame = target:fullFrame()
  local sizingScreen = hs.screen.primaryScreen() or target
  local width = sizingScreen:fullFrame().w * chooserWidthPercent / 100
  return hs.geometry.point(frame.x + (frame.w - width) / 2, frame.y + frame.h * 0.18)
end

-- Tracks how each visible chooser turns a window snapshot into its own rows, so
-- background refreshes can rebuild the right list.
local chooserTransform = {}

-- Show from the last snapshot, then swap in a fresh one: scanning before
-- `show()` is what made the dialog feel delayed.
local function showChooser(chooser, transform)
  chooserTransform[chooser] = transform

  -- Always start from a blank search rather than the previous invocation's.
  chooser:query("")
  chooser:choices(cachedChoices and transform(cachedChoices) or {})
  local topLeft = leftScreenTopLeft()
  if topLeft ~= nil then
    chooser:show(topLeft)
  else
    chooser:show()
  end

  hs.timer.doAfter(0, function()
    if not chooser:isVisible() or chooserTransform[chooser] ~= transform then
      return
    end
    -- Keep whatever the user has already typed while the scan was running.
    local query = chooser:query()
    chooser:choices(transform(collectChoices()))
    chooser:query(query)
  end)
end

local function refreshVisibleChooser(chooser, selectedRow)
  local transform = chooserTransform[chooser]
  if transform == nil then
    return
  end

  local query = chooser:query()
  chooser:choices(transform(collectChoices()))

  -- Preserve the user's search and keep selection near its prior row after a
  -- process disappears from the list.
  chooser:query(query)
  chooser:selectedRow(selectedRow)
end

local function forceQuitSelectedApp()
  local chooser = pairChooser
  if not chooser:isVisible() then
    return
  end

  local selectedRow = chooser:selectedRow()
  local app = appForChoice(chooser:selectedRowContents())
  if app == nil then
    hs.alert.show("Select an app or window first")
    return
  end

  local appName = app:name()
  app:kill9()
  hs.alert.show("Force quit " .. appName, 0.7)
  hs.timer.doAfter(0.05, function()
    if chooser:isVisible() then
      refreshVisibleChooser(chooser, selectedRow)
    end
  end)
end

local function pairFocusedWindow(sourceSide, targetSide)
  local sourceWindow = hs.window.focusedWindow()
  if sourceWindow == nil then
    hs.alert.show("No focused window to pair")
    return
  end

  local sourceWindowID = sourceWindow:id()
  local transform = pairChoicesFor(sourceWindowID)
  if #transform(cachedChoices or collectChoices()) == 0 then
    hs.alert.show("No other open windows to pair")
    return
  end

  -- Move the original window first through Rectangle's direct command URL.
  rectangleMove(sourceSide)

  pairTargetSide = targetSide
  pairRequest = pairRequest + 1
  local request = pairRequest
  hs.timer.doAfter(0.08, function()
    -- Ignore a stale timer if the shortcut was pressed again during a transition.
    if request == pairRequest then
      showChooser(pairChooser, transform)
    end
  end)
end

-- Ctrl-Option-Shift-Left: current window left, selected window right.
hs.hotkey.bind(pairingModifiers, "left", function()
  pairFocusedWindow("left", "right")
end)

-- Ctrl-Option-Shift-Right: current window right, selected window left.
hs.hotkey.bind(pairingModifiers, "right", function()
  pairFocusedWindow("right", "left")
end)

-- Cmd-Shift-Space: pinned apps, window search, and > actions (switcher.lua).
hs.hotkey.bind({ "cmd", "shift" }, "space", switcher.show)

-- Optional machine-specific config, kept outside this repo.
local localConfig = os.getenv("HOME") .. "/.hammerspoon-local/init.lua"
if hs.fs.attributes(localConfig) then
  dofile(localConfig)
end

-- Cmd-Delete in the pair picker force quits the highlighted app. Keycode 51 is
-- Delete; requiring Cmd exactly leaves a bare Delete editing the search field.
-- The switcher's webview reads its own keys.
local deleteKeyCode = 51
local deleteKeyWatcher = hs.eventtap.new({ hs.eventtap.event.types.keyDown }, function(event)
  if event:getKeyCode() == deleteKeyCode and event:getFlags():containExactly({ "cmd" }) and pairChooser:isVisible() then
    forceQuitSelectedApp()
    return true
  end
  return false
end)
deleteKeyWatcher:start()

-- Icons, the first scan and the switcher page load a second after a reload,
-- so the reload itself stays quick.
hs.timer.doAfter(1, function()
  for _, app in ipairs(hs.application.runningApplications()) do
    appIcon(app)
  end
  collectChoices()
  switcher.prewarm()
end)
