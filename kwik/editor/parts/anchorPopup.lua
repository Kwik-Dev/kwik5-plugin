local name = ...
local parent, root = newModule(name)

local M = {}

local function clamp(value, minValue, maxValue)
  if value < minValue then
    return minValue
  elseif value > maxValue then
    return maxValue
  end
  return value
end

local function toText(value)
  local text = string.format("%.3f", value)
  text = text:gsub("0+$", "")
  text = text:gsub("%.$", "")
  if text == "-0" then
    text = "0"
  end
  return text
end

function M:setLockEnabled(enabled)
  self.lockEnabled = enabled and true or false
  if self.lockRect then
    if self.lockEnabled then
      self.lockRect:setFillColor(0.1, 0.45, 0.9)
    else
      self.lockRect:setFillColor(0.4, 0.4, 0.4)
    end
  end
end

function M:setValue(value)
  local ratio = clamp(value, 0, 1)
  self.currentValue = ratio
  if self.knob then
    self.knob.x = self.railLeft + (self.railRight - self.railLeft) * ratio
  end
  if self.valueText then
    self.valueText.text = toText(ratio)
  end
end

function M:hide()
  if self.group then
    self.group.isVisible = false
  end
end

function M:show()
  if self.group then
    self.group.isVisible = true
  end
end

function M:destroy()
  if self.group then
    self.group:removeSelf()
    self.group = nil
  end
end

local function new(params)
  local instance = setmetatable({}, {__index = M})

  instance.parentGroup = params.parentGroup
  instance.x = params.x
  instance.y = params.y
  instance.width = params.width or 180
  instance.height = params.height or 78
  instance.title = params.title or "anchor"
  instance.axis = params.axis or "x"
  instance.onValueChanged = params.onValueChanged
  instance.onLockToggle = params.onLockToggle
  instance.onCancel = params.onCancel
  instance.lockEnabled = params.lockEnabled and true or false
  instance.currentValue = clamp(params.value or 0.5, 0, 1)

  local group = display.newGroup()
  instance.parentGroup:insert(group)
  instance.group = group

  local bg = display.newRoundedRect(group, instance.x + instance.width * 0.5, instance.y, instance.width, instance.height, 8)
  bg:setFillColor(0.12, 0.12, 0.16, 0.95)

  local title = display.newText({
    parent = group,
    text = instance.title,
    x = instance.x + 10,
    y = instance.y - 23,
    width = 70,
    font = native.systemFont,
    fontSize = 11,
    align = "left"
  })
  title.anchorX = 0

  local valueText = display.newText({
    parent = group,
    text = toText(instance.currentValue),
    x = instance.x + instance.width - 10,
    y = instance.y - 23,
    width = 40,
    font = native.systemFont,
    fontSize = 11,
    align = "right"
  })
  valueText.anchorX = 1

  local lockRect = display.newRoundedRect(group, instance.x + 35, instance.y, 54, 18, 6)
  local lockText = display.newText({
    parent = group,
    text = "Lock " .. instance.axis,
    x = instance.x + 35,
    y = instance.y,
    font = native.systemFont,
    fontSize = 10
  })

  instance.railLeft = instance.x + 70
  instance.railRight = instance.x + instance.width - 12
  local railY = instance.y + 10
  local rail = display.newRect(group, (instance.railLeft + instance.railRight) * 0.5, railY, instance.railRight - instance.railLeft, 4)
  rail:setFillColor(0.7, 0.7, 0.7)

  local knob = display.newCircle(group, instance.railLeft, railY, 7)
  knob:setFillColor(0.95, 0.95, 0.95)

  local cancelRect = display.newRoundedRect(group, instance.x + instance.width - 35, instance.y + 24, 54, 18, 6)
  cancelRect:setFillColor(0.4, 0.2, 0.2)
  local cancelText = display.newText({
    parent = group,
    text = "Cancel",
    x = instance.x + instance.width - 35,
    y = instance.y + 24,
    font = native.systemFont,
    fontSize = 10
  })

  instance.valueText = valueText
  instance.lockRect = lockRect
  instance.rail = rail
  instance.knob = knob

  local function applyByTouchX(touchX)
    local ratio = clamp((touchX - instance.railLeft) / (instance.railRight - instance.railLeft), 0, 1)
    instance:setValue(ratio)
    if instance.onValueChanged then
      instance.onValueChanged(ratio)
    end
  end

  local function railTouch(event)
    if event.phase == "began" or event.phase == "moved" then
      applyByTouchX(event.x)
    end
    return true
  end

  local function knobTouch(event)
    if event.phase == "began" then
      display.getCurrentStage():setFocus(event.target)
      event.target.isFocus = true
      applyByTouchX(event.x)
    elseif event.target.isFocus then
      if event.phase == "moved" then
        applyByTouchX(event.x)
      elseif event.phase == "ended" or event.phase == "cancelled" then
        display.getCurrentStage():setFocus(nil)
        event.target.isFocus = false
        applyByTouchX(event.x)
      end
    end
    return true
  end

  local function toggleLock()
    instance:setLockEnabled(not instance.lockEnabled)
    if instance.onLockToggle then
      instance.onLockToggle(instance.lockEnabled)
    end
    return true
  end

  local function cancelTap()
    if instance.onCancel then
      instance.onCancel()
    end
    return true
  end

  rail:addEventListener("touch", railTouch)
  knob:addEventListener("touch", knobTouch)
  lockRect:addEventListener("tap", toggleLock)
  lockText:addEventListener("tap", toggleLock)
  cancelRect:addEventListener("tap", cancelTap)
  cancelText:addEventListener("tap", cancelTap)

  instance:setLockEnabled(instance.lockEnabled)
  instance:setValue(instance.currentValue)

  return instance
end

M.new = new

return M
