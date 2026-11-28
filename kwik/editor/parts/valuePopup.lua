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

local function toIntegerCeil(value)
  return math.ceil(value)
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

function M:setValue(value)
  if self.mode == "options" then
    self.currentValue = value
    if self.valueText then
      self.valueText.text = tostring(value)
    end
    if self.optionText then
      self.optionText.text = tostring(value)
    end
    return
  end

  local nextValue = value
  if self.integerOnly then
    nextValue = toIntegerCeil(nextValue)
  end
  nextValue = clamp(nextValue, self.minValue, self.maxValue)
  local range = (self.maxValue - self.minValue)
  local ratio = 0
  if range ~= 0 then
    ratio = clamp((nextValue - self.minValue) / range, 0, 1)
  end
  self.currentValue = nextValue
  if self.knob then
    self.knob.x = self.railLeft + (self.railRight - self.railLeft) * ratio
  end
  if self.valueText then
    self.valueText.text = toText(self.currentValue)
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
  instance.width = params.width or 210
  instance.height = params.height or 84
  instance.title = params.title or "value"
  instance.mode = params.mode or "range"
  instance.minValue = params.minValue or 0
  instance.maxValue = params.maxValue or 1
  instance.currentValue = params.value or instance.minValue
  instance.onValueChanged = params.onValueChanged
  instance.onCancel = params.onCancel
  instance.onBackgroundTap = params.onBackgroundTap
  instance.onOptionTap = params.onOptionTap
  instance.integerOnly = params.integerOnly == true

  local group = display.newGroup()
  instance.parentGroup:insert(group)
  instance.group = group

  local dismissRect = display.newRect(
    group,
    display.contentCenterX,
    display.contentCenterY,
    display.actualContentWidth,
    display.actualContentHeight
  )
  dismissRect:setFillColor(0, 0, 0, 0.01)

  local bg = display.newRoundedRect(group, instance.x + instance.width * 0.5, instance.y, instance.width, instance.height, 8)
  bg:setFillColor(0.12, 0.12, 0.16, 0.95)

  local function backgroundTap()
    if instance.onBackgroundTap then
      instance.onBackgroundTap()
    end
    return true
  end

  dismissRect:addEventListener("tap", backgroundTap)

  local title = display.newText({
    parent = group,
    text = instance.title,
    x = instance.x + 10,
    y = instance.y - 24,
    width = 110,
    font = native.systemFont,
    fontSize = 11,
    align = "left"
  })
  title.anchorX = 0

  local valueText = display.newText({
    parent = group,
    text = tostring(instance.currentValue),
    x = instance.x + instance.width - 10,
    y = instance.y - 24,
    width = 70,
    font = native.systemFont,
    fontSize = 11,
    align = "right"
  })
  valueText.anchorX = 1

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

  local function cancelTap()
    if instance.onCancel then
      instance.onCancel()
    end
    return true
  end

  cancelRect:addEventListener("tap", cancelTap)
  cancelText:addEventListener("tap", cancelTap)

  instance.valueText = valueText

  if instance.mode == "range" then
    instance.railLeft = instance.x + 14
    instance.railRight = instance.x + instance.width - 76
    local railY = instance.y + 9
    local rail = display.newRect(group, (instance.railLeft + instance.railRight) * 0.5, railY, instance.railRight - instance.railLeft, 4)
    rail:setFillColor(0.7, 0.7, 0.7)

    local knob = display.newCircle(group, instance.railLeft, railY, 7)
    knob:setFillColor(0.95, 0.95, 0.95)

    instance.rail = rail
    instance.knob = knob

    local function applyByTouchX(touchX)
      local ratio = clamp((touchX - instance.railLeft) / (instance.railRight - instance.railLeft), 0, 1)
      local value = instance.minValue + ratio * (instance.maxValue - instance.minValue)
      if instance.integerOnly then
        value = toIntegerCeil(value)
      end
      instance:setValue(value)
      if instance.onValueChanged then
        instance.onValueChanged(instance.currentValue)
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

    rail:addEventListener("touch", railTouch)
    knob:addEventListener("touch", knobTouch)
    instance:setValue(instance.currentValue)
  else
    local optionRect = display.newRoundedRect(group, instance.x + 65, instance.y + 9, 110, 20, 6)
    optionRect:setFillColor(0.1, 0.45, 0.9)
    local optionText = display.newText({
      parent = group,
      text = tostring(instance.currentValue),
      x = instance.x + 65,
      y = instance.y + 9,
      width = 102,
      font = native.systemFont,
      fontSize = 10,
      align = "center"
    })

    instance.optionRect = optionRect
    instance.optionText = optionText

    local function optionTap()
      if instance.onOptionTap then
        local value = instance.onOptionTap(instance.currentValue)
        if value ~= nil then
          instance:setValue(value)
        end
      end
      return true
    end

    optionRect:addEventListener("tap", optionTap)
    optionText:addEventListener("tap", optionTap)
    instance:setValue(instance.currentValue)
  end

  return instance
end

M.new = new

return M
