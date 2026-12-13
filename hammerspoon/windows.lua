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

-- The icon as a small PNG data URL, for the webview.
function M.iconURL(bundleID)
  if bundleID == nil then
    return nil
  end
  if iconURLCache[bundleID] == nil then
    local image = M.bundleIcon(bundleID)
    iconURLCache[bundleID] = image and image:copy():setSize({ w = 64, h = 64 }):encodeAsURLString(false, "PNG") or false
  end
  return iconURLCache[bundleID] or nil
end

-- `kind() == 1` is a regular Dock app. This drops UI agents such as
-- Notification Center, whose windows are not useful here.
function M.isUserApp(app)
  return app ~= nil and app:kind() == 1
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
