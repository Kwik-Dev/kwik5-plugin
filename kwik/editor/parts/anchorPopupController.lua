local name = ...
local parent, root = newModule(name)

local popupView = require(parent .. "anchorPopup")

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

local function findPropObj(classProps, propName)
  for i, obj in next, classProps.objs or {} do
    if obj.text == propName then
      return obj
    end
  end
end

local function applyAnchorValue(classProps, axis, newAnchor, keepPosition)
  local targetObject = classProps.targetObject
  if not targetObject then
    return
  end

  local anchorName = axis == "x" and "anchorX" or "anchorY"
  local posName = axis == "x" and "x" or "y"
  local anchorObj = findPropObj(classProps, anchorName)
  local posObj = findPropObj(classProps, posName)

  local oldAnchor = tonumber(targetObject[anchorName])
  if oldAnchor == nil and anchorObj and anchorObj.field then
    oldAnchor = tonumber(anchorObj.field.text)
  end
  oldAnchor = oldAnchor or 0.5

  local oldPos = tonumber(targetObject[posName])
  if oldPos == nil and posObj and posObj.field then
    oldPos = tonumber(posObj.field.text)
  end
  oldPos = oldPos or 0

  local size = axis == "x" and (targetObject.contentWidth or targetObject.width or 0) or (targetObject.contentHeight or targetObject.height or 0)
  local newPos = oldPos
  if keepPosition then
    newPos = oldPos + (newAnchor - oldAnchor) * size
  end

  targetObject[anchorName] = newAnchor
  if keepPosition then
    targetObject[posName] = newPos
  end

  if anchorObj and anchorObj.field then
    anchorObj.field.text = toText(newAnchor)
  end
  if keepPosition and posObj and posObj.field then
    posObj.field.text = toText(newPos)
  end
end

local function restoreAnchorValue(classProps, axis, anchorValue, posValue)
  local targetObject = classProps.targetObject
  if not targetObject then
    return
  end
  local anchorName = axis == "x" and "anchorX" or "anchorY"
  local posName = axis == "x" and "x" or "y"
  local anchorObj = findPropObj(classProps, anchorName)
  local posObj = findPropObj(classProps, posName)

  targetObject[anchorName] = anchorValue
  targetObject[posName] = posValue

  if anchorObj and anchorObj.field then
    anchorObj.field.text = toText(anchorValue)
  end
  if posObj and posObj.field then
    posObj.field.text = toText(posValue)
  end
end

function M.destroy(classProps)
  if classProps and classProps.anchorPopup then
    classProps.anchorPopup:destroy()
    classProps.anchorPopup = nil
  end
end

function M.hide(classProps)
  if classProps and classProps.anchorPopup then
    classProps.anchorPopup:hide()
  end
end

function M.show(event, classProps)
  local targetObject = classProps.targetObject
  if targetObject == nil then
    return
  end

  local axis = event.target.text == "anchorY" and "y" or "x"
  local anchorName = axis == "x" and "anchorX" or "anchorY"

  classProps.anchorLock = classProps.anchorLock or {x = true, y = true}
  local isLockOn = classProps.anchorLock[axis]

  local anchorObj = findPropObj(classProps, anchorName)
  local currentValue = tonumber(anchorObj and anchorObj.field and anchorObj.field.text)
  if currentValue == nil then
    currentValue = tonumber(targetObject[anchorName]) or 0.5
  end
  currentValue = clamp(currentValue, 0, 1)
  local initialAnchor = currentValue
  local initialPos = tonumber(targetObject[axis == "x" and "x" or "y"]) or 0

  M.destroy(classProps)

  local popupWidth = 180
  local rowLeft = classProps.x or 0
  local rowY = event.target.y
  if event.target.rect then
    rowLeft = event.target.rect.x - event.target.rect.width * 0.5
  end
  local popupX = rowLeft - popupWidth - 10

  classProps.anchorPopup = popupView.new({
    parentGroup = classProps.group,
    x = popupX,
    y = rowY,
    width = popupWidth,
    title = anchorName,
    axis = axis,
    value = currentValue,
    lockEnabled = isLockOn,
    onValueChanged = function(value)
      applyAnchorValue(classProps, axis, value, classProps.anchorLock[axis])
    end,
    onLockToggle = function(enabled)
      classProps.anchorLock[axis] = enabled
    end,
    onCancel = function()
      restoreAnchorValue(classProps, axis, initialAnchor, initialPos)
      if classProps.anchorPopup then
        classProps.anchorPopup:setValue(initialAnchor)
      end
    end
  })
end

return M
