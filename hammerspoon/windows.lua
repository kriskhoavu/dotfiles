-- Window and app helpers shared by the switcher and the pair picker.

local M = {}

local iconCache = {}
local iconURLCache = {}

-- Loading an app icon can hit LaunchServices and the disk: cache it.
function M.bundleIcon(bundleID)
  if bundleID == nil then
    return nil
  end
  if iconCache[bundleID] == nil then
    iconCache[bundleID] = hs.image.imageFromAppBundle(bundleID) or false
  end
  return iconCache[bundleID] or nil
end

-- The icon as a small PNG data URL, for the webview. bitmapRepresentation
-- keeps one 72 px bitmap (36 pt tiles at 2x), ~10 KB. setSize kept every
-- size the app ships, ~58 KB.
function M.iconURL(bundleID)
  if bundleID == nil then
    return nil
  end
  if iconURLCache[bundleID] == nil then
    local image = M.bundleIcon(bundleID)
    iconURLCache[bundleID] = image and image:bitmapRepresentation({ w = 72, h = 72 }):encodeAsURLString(false, "PNG") or false
  end
  return iconURLCache[bundleID] or nil
end

-- `kind() == 1` is a regular Dock app. This drops UI agents such as
-- Notification Center, whose windows are not useful here.
-- An app's kind never changes, and asking 120 apps costs ~20 ms: cache by pid.
local userAppByPid = {}
function M.isUserApp(app)
  if app == nil then
    return false
  end
  local pid = app:pid()
  local value = userAppByPid[pid]
  if value == nil then
    value = app:kind() == 1
    userAppByPid[pid] = value
  end
  return value
end

-- `isStandard()` is too strict: some apps maximize with another subrole.
-- AXUnknown is where apps park invisible helper panels (Cisco Secure Client).
function M.isSelectableWindow(window)
  return window:id() ~= nil
    and window:role() == "AXWindow"
    and window:subrole() ~= "AXUnknown"
    and not window:isMinimized()
end

return M
