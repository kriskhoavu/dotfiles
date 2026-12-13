-- Puts two windows side by side on one screen, Stage Manager included.
--
-- With Stage Manager on, focusing the second window pushes the first into the
-- strip: they sit in different stages. No API joins stages, and the strip's
-- AXAddToStage action does nothing. A Shift-click on the strip thumbnail
-- does, but only while the strip is on screen, so the halves leave room for it.

local M = {}

local STRIP_ROOM = 180 -- px kept free for the Stage Manager strip
local STEP = 0.3 -- s for Stage Manager to finish each move
local POLL = 0.1 -- s between strip checks
local POLL_LIMIT = 30 -- checks before giving up (3 s)

local function stageManagerOn()
  local prefs = hs.plist.read(os.getenv("HOME") .. "/Library/Preferences/com.apple.WindowManager.plist")
  local value = prefs and prefs.GloballyEnabled
  return value == true or value == 1
end

local function stageManagerRoot()
  local app = hs.application.find("com.apple.WindowManager")
  return app and hs.axuielement.applicationElement(app) or nil
end

-- { space = <AXGroup frame>, strip = <AXList>, buttons = { ... } } per screen.
local function strips()
  local root = stageManagerRoot()
  local result = {}
  for _, space in ipairs(root and root:attributeValue("AXChildren") or {}) do
    local pos, size = space:attributeValue("AXPosition"), space:attributeValue("AXSize")
    for _, strip in ipairs(space:attributeValue("AXChildren") or {}) do
      if strip:attributeValue("AXRole") == "AXList" then
        table.insert(result, {
          space = pos and size and hs.geometry.rect(pos.x, pos.y, size.w, size.h),
          strip = strip,
          buttons = strip:attributeValue("AXChildren") or {},
        })
      end
    end
  end
  return result
end

local function stripFor(screen)
  local frame = screen:fullFrame()
  for _, entry in ipairs(strips()) do
    if entry.space and math.abs(entry.space.x - frame.x) < 2 then
      return entry
    end
  end
end

-- The strip's side on this screen. It sits off screen when windows cover it,
-- but keeps its side.
local function stripSide(screen)
  local entry = stripFor(screen)
  local pos = entry and entry.strip:attributeValue("AXPosition")
  if not pos then
    return "left"
  end
  return pos.x > entry.space.x + entry.space.w / 2 and "right" or "left"
end

local function findThumbnail(screen, window)
  local entry = stripFor(screen)
  if not entry then
    return nil
  end
  -- The strip label can be shorter than the window title: Chrome's AX title
  -- ends in " - Left view - Google Chrome", its thumbnail drops that suffix.
  local title, appName = window:title() or "", window:application():name()
  local best, bestScore = nil, 0
  for _, button in ipairs(entry.buttons) do
    local label = button:attributeValue("AXTitle") or ""
    local score = 0
    if label == title then
      score = 3
    elseif label ~= "" and title:sub(1, #label) == label then
      score = 2
    elseif label == appName then
      score = 1
    end
    if score > bestScore then
      best, bestScore = button, score
    end
  end
  return best
end

-- Shift-click adds a strip item to the current stage.
local function shiftClick(element)
  local pos, size = element:attributeValue("AXPosition"), element:attributeValue("AXSize")
  local point = { x = pos.x + size.w / 2, y = pos.y + size.h / 2 }
  local saved = hs.mouse.absolutePosition()
  local types = hs.eventtap.event.types
  hs.mouse.absolutePosition(point)
  hs.eventtap.event.newMouseEvent(types.leftMouseDown, point, { "shift" }):post()
  hs.eventtap.event.newMouseEvent(types.leftMouseUp, point, { "shift" }):post()
  hs.mouse.absolutePosition(saved)
end

-- Runs fn1, waits STEP, runs fn2, and so on: Stage Manager animates each move.
local function sequence(steps, index)
  index = index or 1
  if steps[index] == nil then
    return
  end
  steps[index]()
  hs.timer.doAfter(STEP, function()
    sequence(steps, index + 1)
  end)
end

function M.sideBySide(leftWindowID, rightWindowID, screen)
  local left, right = hs.window.get(leftWindowID), hs.window.get(rightWindowID)
  if left == nil or right == nil or screen == nil then
    hs.alert.show("That window or screen is no longer available")
    return
  end

  local stage = stageManagerOn()
  local frame = screen:frame()
  local room = stage and STRIP_ROOM or 0
  local x = (stage and stripSide(screen) == "left") and frame.x + room or frame.x
  local half = (frame.w - room) / 2
  local leftRect = hs.geometry.rect(x, frame.y, half, frame.h)
  local rightRect = hs.geometry.rect(x + half, frame.y, half, frame.h)

  local function place()
    left:setFrame(leftRect, 0)
    right:setFrame(rightRect, 0)
  end

  if not stage then
    place()
    right:raise()
    left:focus()
    return
  end

  local function finish()
    place()
    left:focus()
  end

  -- Slow apps (Outlook) reach the strip late, and the thumbnail slides in.
  -- Wait until it holds still, click, and click again if it stays in the strip.
  local function addRightToStage(clicks, polls, lastPos)
    local thumbnail = findThumbnail(screen, right)
    local pos = thumbnail and thumbnail:attributeValue("AXPosition")
    if clicks > 0 and thumbnail == nil then
      return finish()
    end
    -- No thumbnail at all: both windows already share the stage.
    if polls > POLL_LIMIT then
      return finish()
    end
    local still = pos and lastPos and math.abs(pos.x - lastPos.x) < 1 and math.abs(pos.y - lastPos.y) < 1
    if not still or clicks >= 2 then
      return hs.timer.doAfter(POLL, function()
        addRightToStage(clicks, polls + 1, pos)
      end)
    end
    shiftClick(thumbnail)
    hs.timer.doAfter(STEP, function()
      addRightToStage(clicks + 1, polls + 1, nil)
    end)
  end

  -- The right window goes to the screen first, then the left one takes the
  -- stage and pushes it into that screen's strip, where a Shift-click adds it back.
  sequence({
    function()
      right:focus()
    end,
    function()
      right:setFrame(rightRect, 0)
    end,
    function()
      left:focus()
      left:setFrame(leftRect, 0)
    end,
    function()
      addRightToStage(0, 0, nil)
    end,
  })
end

return M
