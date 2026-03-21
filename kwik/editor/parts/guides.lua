local M = {}

local scale = kwikGlobal.scale
local guideColor = {0.2, 1, 0.2, 0.9}

function M:createGuides(parentGroup)
  local group = display.newGroup()

  local cx = display.contentCenterX
  local cy = display.contentCenterY

  -- Center cross
  local screenCrossH = display.newLine(cx - 20, cy, cx + 20, cy)
  local screenCrossV = display.newLine(cx, cy - 20, cx, cy + 20)
  screenCrossH:setStrokeColor(unpack(guideColor))
  screenCrossV:setStrokeColor(unpack(guideColor))
  screenCrossH.strokeWidth = 2
  screenCrossV.strokeWidth = 2
  group:insert(screenCrossH)
  group:insert(screenCrossV)

  -- Boundary guide lines
  local areaWidth = 480 * scale
  local areaHeight = 320 * scale
  if system.orientation == "portrait" then
    areaWidth = 320 * scale
    areaHeight = 480 * scale
  end

  local topGuideLine = display.newLine(cx - areaWidth / 2, cy - areaHeight / 2, cx + areaWidth / 2, cy - areaHeight / 2)
  topGuideLine.strokeWidth = 2
  topGuideLine:setStrokeColor(unpack(guideColor))

  local bottomGuideLine = display.newLine(cx - areaWidth / 2, cy + areaHeight / 2, cx + areaWidth / 2, cy + areaHeight / 2)
  bottomGuideLine.strokeWidth = 2
  bottomGuideLine:setStrokeColor(unpack(guideColor))

  local leftGuideLine = display.newLine(cx - areaWidth / 2, cy - areaHeight / 2, cx - areaWidth / 2, cy + areaHeight / 2)
  leftGuideLine.strokeWidth = 2
  leftGuideLine:setStrokeColor(unpack(guideColor))

  local rightGuideLine = display.newLine(cx + areaWidth / 2, cy - areaHeight / 2, cx + areaWidth / 2, cy + areaHeight / 2)
  rightGuideLine.strokeWidth = 2
  rightGuideLine:setStrokeColor(unpack(guideColor))

  group:insert(topGuideLine)
  group:insert(bottomGuideLine)
  group:insert(leftGuideLine)
  group:insert(rightGuideLine)

  self.group = group
  parentGroup:insert(group)
end

function M:removeGuides()
  if self.group == nil then return end
  self.group:removeSelf()
  self.group = nil
end

function M:hide()
  self.group.isVisible = false
end

function M:show()
  self.group.isVisible = true
end

function M:destroy()
  if self.group then
    self.group:removeSelf()
    self.group = nil
  end
end

return M