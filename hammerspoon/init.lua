-- Window pairing powered by Hammerspoon + Rectangle.
-- Rectangle owns placement; Hammerspoon supplies the searchable second-window picker.

local pairingModifiers = { "ctrl", "alt", "shift" }
local windowSwitcherModifiers = { "cmd", "shift" }
local chooserWidthPercent = 32
local iconCache = {}
local pairTargetSide = nil
local pairRequest = 0

-- Pinned to the top of Cmd-Shift-Space, running or not. Cmd-<n> in the
-- chooser (or Enter on the row) focuses the app, or opens it.
local pinnedApps = {
  { key = "1", name = "WezTerm", bundleID = "com.github.wez.wezterm" },
  { key = "2", name = "Chrome", bundleID = "com.google.Chrome" },
  { key = "3", name = "Safari", bundleID = "com.apple.Safari" },
  { key = "4", name = "Claude", bundleID = "com.anthropic.claudefordesktop" },
}
local pinnedBundleIDs = {}
for _, pin in ipairs(pinnedApps) do
  pinnedBundleIDs[pin.bundleID] = true
end

local function rectangleMove(direction)
  hs.urlevent.openURL("rectangle://execute-action?name=" .. direction .. "-half")
end

local function bundleIcon(bundleID)
  -- Loading an app icon can hit LaunchServices/the disk. Keep that work out of
  -- every chooser refresh, especially on the first few invocations.
  if iconCache[bundleID] == nil then
    iconCache[bundleID] = hs.image.imageFromAppBundle(bundleID) or false
  end
  return iconCache[bundleID] or nil
end

local function appIcon(app)
  local bundleID = app:bundleID()
  return bundleID and bundleIcon(bundleID) or nil
end

local function isUserApp(app)
  -- `kind() == 1` means a regular Dock application. This excludes macOS UI
  -- agents such as Notification Center, whose AX windows are not useful here.
  return app ~= nil and app:kind() == 1
end

local function isSelectableWindow(window)
  -- `isStandard()` is too strict: some apps maximize with a non-standard
  -- subrole. AXWindow still filters out things like Chrome's status-bar window.
  --
  -- `AXUnknown` is where apps park invisible helper panels -- Cisco Secure
  -- Client's transparent notification panel would list as a dead row.
  return window:id() ~= nil
    and window:role() == "AXWindow"
    and window:subrole() ~= "AXUnknown"
    and not window:isMinimized()
end

-- One scan feeds both pickers. Scanning is the slowest part of opening a
-- chooser, so the snapshot is reused while a fresh scan runs behind it.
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

local function switcherChoices(choices)
  local windowCount = {}
  for _, choice in ipairs(choices) do
    local bundleID = choice.bundleID or choice.appBundleID
    if bundleID ~= nil then
      windowCount[bundleID] = (windowCount[bundleID] or 0) + 1
    end
  end

  local rows = {}
  for _, pin in ipairs(pinnedApps) do
    local count = windowCount[pin.bundleID]
    table.insert(rows, {
      text = "⌘" .. pin.key .. "  " .. pin.name,
      subText = count and ("Pinned · " .. count .. (count == 1 and " window" or " windows")) or "Pinned · not running, opens it",
      image = bundleIcon(pin.bundleID),
      pinnedBundleID = pin.bundleID,
    })
  end
  -- Pinned apps show once, as their pinned row.
  for _, choice in ipairs(choices) do
    if not pinnedBundleIDs[choice.bundleID or choice.appBundleID] then
      table.insert(rows, choice)
    end
  end
  return rows
end

-- Focuses the app's last window; launches it, or reopens a window, when it has none.
local function openPinnedApp(bundleID)
  if not hs.application.launchOrFocusByBundleID(bundleID) then
    hs.alert.show("Could not open " .. bundleID)
  end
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

-- Reuse the native chooser views instead of constructing them in the hotkey
-- callbacks. This removes their first-use initialization from the interaction.
local windowSwitcher = hs.chooser.new(function(choice)
  if choice ~= nil and choice.pinnedBundleID ~= nil then
    openPinnedApp(choice.pinnedBundleID)
    return
  end
  local window = choice and usableWindow(choice.windowID) or nil
  if window ~= nil then
    window:focus()
  elseif choice ~= nil and choice.appBundleID ~= nil then
    local app = hs.application.get(choice.appBundleID)
    if app ~= nil then
      app:activate()
    else
      hs.alert.show("That app is no longer running")
    end
  elseif choice ~= nil then
    hs.alert.show("That window is no longer available")
  end
end)
  :placeholderText("Search an open app or window")
  :rows(12)
  :width(chooserWidthPercent)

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

local function showWindowSwitcher()
  showChooser(windowSwitcher, switcherChoices)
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
  local chooser = windowSwitcher:isVisible() and windowSwitcher
    or pairChooser:isVisible() and pairChooser
    or nil
  if chooser == nil then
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

-- Cmd-Shift-Space: searchable replacement for app/window switching.
hs.hotkey.bind(windowSwitcherModifiers, "space", showWindowSwitcher)

-- Cmd-Delete force quits the highlighted app. Keycode 51 is Delete; requiring
-- Cmd exactly leaves a bare Delete editing the search field. Returning true
-- consumes the key only while a chooser is visible.
-- Cmd-1..4 in Cmd-Shift-Space open the pinned apps.
local deleteKeyCode = 51
local pinnedByKeyCode = {}
for _, pin in ipairs(pinnedApps) do
  pinnedByKeyCode[hs.keycodes.map[pin.key]] = pin
end

local deleteKeyWatcher = hs.eventtap.new({ hs.eventtap.event.types.keyDown }, function(event)
  if not event:getFlags():containExactly({ "cmd" }) then
    return false
  end
  local keyCode = event:getKeyCode()
  if keyCode == deleteKeyCode and (windowSwitcher:isVisible() or pairChooser:isVisible()) then
    forceQuitSelectedApp()
    return true
  end
  local pin = pinnedByKeyCode[keyCode]
  if pin ~= nil and windowSwitcher:isVisible() then
    windowSwitcher:hide()
    openPinnedApp(pin.bundleID)
    return true
  end
  return false
end)
deleteKeyWatcher:start()

-- Preload icons shortly after config load, while the user is not interacting.
-- This is deliberately deferred so a reload itself stays responsive.
hs.timer.doAfter(1, function()
  for _, app in ipairs(hs.application.runningApplications()) do
    appIcon(app)
  end
  for _, pin in ipairs(pinnedApps) do
    bundleIcon(pin.bundleID)
  end
  collectChoices()
end)

