local name = ...
local parent, root = newModule(name)

local popupView = require(parent .. "valuePopup")

local M = {}

local blendModes = {"normal", "add", "multiply", "screen"}
local scaledAt1xSet = table:mySet{
  "x",
  "y",
  "width",
  "height",
  "randXStart",
  "randXEnd",
  "randYStart",
  "randYEnd"
}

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

local function findPropObj(classProps, propName)
  for i, obj in next, classProps.objs or {} do
    if obj.text == propName then
      return obj
    end
  end
end

local function getDim(shortMax, longMax)
  local isPortrait = display.contentHeight > display.contentWidth
  if isPortrait then
    return longMax, shortMax
  end
  return shortMax, longMax
end

local function getConfig(propName)
  local shortMax, longMax = getDim(320, 480)
  local cfg = {
    alpha = {mode = "range", min = 0, max = 1},
    blendMode = {mode = "options", values = blendModes},
    height = {mode = "range", min = 0, max = shortMax},
    width = {mode = "range", min = 0, max = longMax},
    x = {mode = "range", min = 0, max = shortMax},
    y = {mode = "range", min = 0, max = longMax},
    rotation = {mode = "range", min = 0, max = 360},
    xScale = {mode = "range", min = 0, max = 4},
    yScale = {mode = "range", min = 0, max = 4},
    randXStart = {mode = "range", min = 0, max = longMax},
    randXEnd = {mode = "range", min = 0, max = longMax},
    randYStart = {mode = "range", min = 0, max = shortMax},
    randYEnd = {mode = "range", min = 0, max = shortMax},
  }
  return cfg[propName]
end

local function toActualValue(propName, displayValue)
  if scaledAt1xSet[propName] then
    return displayValue * 4
  end
  return displayValue
end

local function toDisplayValue(propName, actualValue)
  if scaledAt1xSet[propName] then
    return actualValue / 4
  end
  return actualValue
end

local function toInteger(value)
  if value >= 0 then
    return math.floor(value + 0.5)
  end
  return math.ceil(value - 0.5)
end

local function getRelativeReference(classProps)
  if not (classProps and classProps.UI and classProps.UI.sceneGroup) then
    return nil
  end
  local sceneGroup = classProps.UI.sceneGroup
  local referenceObj = sceneGroup.cat
  if referenceObj == nil then
    return nil
  end
  local baseCenterX, baseCenterY = 480, 320
  if display.contentHeight > display.contentWidth then
    baseCenterX, baseCenterY = 320, 480
  end
  local scaleX = display.contentCenterX / baseCenterX
  local scaleY = display.contentCenterY / baseCenterY
  if scaleX <= 0 or scaleY <= 0 then
    return nil
  end
  return {
    x = referenceObj.x,
    y = referenceObj.y,
    baseX = referenceObj.x / scaleX,
    baseY = referenceObj.y / scaleY
  }
end

local function getCurrentValue(classProps, propName, cfg)
  local propObj = findPropObj(classProps, propName)
  local targetObject = classProps.targetObject

  if cfg.mode == "options" then
    if propObj and propObj.field and propObj.field.text ~= "" then
      return propObj.field.text
    end
    if targetObject and targetObject[propName] then
      return tostring(targetObject[propName])
    end
    return cfg.values[1]
  end

  local value = nil
  if scaledAt1xSet[propName] then
    if targetObject and targetObject[propName] ~= nil then
      value = toDisplayValue(propName, tonumber(targetObject[propName]) or 0)
    elseif propObj and propObj.field and propObj.field.text ~= "" then
      value = toDisplayValue(propName, tonumber(propObj.field.text) or 0)
    end
  else
    if propObj and propObj.field and propObj.field.text ~= "" then
      value = tonumber(propObj.field.text)
    end
    if value == nil and targetObject and targetObject[propName] ~= nil then
      value = toDisplayValue(propName, tonumber(targetObject[propName]) or 0)
    end
  end
  value = value or cfg.min
  return clamp(value, cfg.min, cfg.max)
end

local function setFieldAndObject(classProps, propName, value)
  local propObj = findPropObj(classProps, propName)
  local targetObject = classProps.targetObject

  if type(value) == "number" then
    local actualValue = toActualValue(propName, value)
    local saveValue = actualValue

    if propName == "x" or propName == "y" then
      local ref = getRelativeReference(classProps)
      if ref then
        if propName == "x" then
          saveValue = ref.baseX + (actualValue - ref.x)
        else
          saveValue = ref.baseY + (actualValue - ref.y)
        end
      end
    end

    actualValue = toInteger(actualValue)
    saveValue = toInteger(saveValue)

    local numericText = tostring(saveValue)
    if propObj and propObj.field then
      propObj.field.text = numericText
    end
    if targetObject then
      targetObject[propName] = actualValue
    end
  else
    if propObj and propObj.field then
      propObj.field.text = tostring(value)
    end
    if targetObject then
      targetObject[propName] = value
    end
  end
end

function M.destroy(classProps)
  if classProps and classProps.valuePopup then
    classProps.valuePopup:destroy()
    classProps.valuePopup = nil
  end
end

function M.hide(classProps)
  if classProps and classProps.valuePopup then
    classProps.valuePopup:hide()
  end
end

function M.show(event, classProps)
  local targetObject = classProps.targetObject
  if targetObject == nil then
    return
  end

  local propName = event.target.text
  local cfg = getConfig(propName)
  if cfg == nil then
    return
  end

  local currentValue = getCurrentValue(classProps, propName, cfg)
  local initialValue = currentValue

  M.destroy(classProps)

  local popupWidth = 210
  local rowLeft = classProps.x or 0
  local rowY = event.target.y
  if event.target.rect then
    rowLeft = event.target.rect.x - event.target.rect.width * 0.5
  end
  local popupX = rowLeft - popupWidth - 10

  local mode = cfg.mode
  classProps.valuePopup = popupView.new({
    parentGroup = classProps.group,
    x = popupX,
    y = rowY,
    width = popupWidth,
    title = propName,
    mode = mode,
    integerOnly = mode == "range",
    minValue = cfg.min,
    maxValue = cfg.max,
    value = currentValue,
    onValueChanged = function(value)
      setFieldAndObject(classProps, propName, value)
    end,
    onOptionTap = function(current)
      local nextValue = cfg.values[1]
      for i = 1, #cfg.values do
        if cfg.values[i] == current then
          nextValue = cfg.values[(i % #cfg.values) + 1]
          break
        end
      end
      setFieldAndObject(classProps, propName, nextValue)
      return nextValue
    end,
    onCancel = function()
      setFieldAndObject(classProps, propName, initialValue)
      if classProps.valuePopup then
        classProps.valuePopup:setValue(initialValue)
      end
    end,
    onBackgroundTap = function()
      M.destroy(classProps)
    end
  })
end

return M
