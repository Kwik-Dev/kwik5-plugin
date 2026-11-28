local M = {}
local group = require("com.gieson.PopUp") -- this is display.newGroup()

local function getEditorOffsets()
  local designWidth, designHeight = 480, 320
  if display.contentHeight > display.contentWidth then
    designWidth, designHeight = 320, 480
  end
  local editorWidth = (display.contentWidth - designWidth) * 0.5
  local editorHeight = (display.contentHeight - designHeight) * 0.5
  return editorWidth, editorHeight
end

local transitionTime = 500
--local transitionKillerOff = nil
-- Added mouse over support
local lastButtonRect = nil
local function mouseOver(event)
  if lastButtonRect then
    lastButtonRect.alpha = 0.5
  end
  event.target.alpha = 1
  lastButtonRect = event.target
  return false
end

local options = {
  text = "",
  font = native.systemFont,
  fontSize = 10,
  align = "left"
}

local function tracePopup(action, point)
  print(
    "[TRACE][animation.popup]",
    action,
    "point=", tostring(point and point.name or "nil"),
    "dragStart=", tostring(point and point.dragStartX or "nil"), tostring(point and point.dragStartY or "nil"),
    "ori=", tostring(point and point.oriX or "nil"), tostring(point and point.oriY or "nil"),
    "new=", tostring(point and point.newX or "nil"), tostring(point and point.newY or "nil"),
    "activeEntryX=", tostring(point and point.activeEntryX and point.activeEntryX.text or point and point.activeEntryX and point.activeEntryX.field and point.activeEntryX.field.text or "nil"),
    "activeEntryY=", tostring(point and point.activeEntryY and point.activeEntryY.text or point and point.activeEntryY and point.activeEntryY.field and point.activeEntryY.field.text or "nil")
  )
end

function M:tap(event, target)
  -- print("tap")
  -- printKeys(target)
  -- print(target.eventName)
  if target.eventName == "popup.save" then
    -- tracePopup("save", self.pointA)
    if self.pointA.activeEntryX then
      local function setFieldText(obj, value)
        if obj == nil then
          return
        end
        if obj.field then
          obj.field.text = value
        else
          obj.text = value
        end
      end

      local function getValue(num)
        local t = "+"
        if num < 0  then
          t = "-"
        end
        return t ..num
      end
      if self.bodyName then
        setFieldText(self.pointA.activeEntryX, self.bodyName..".x" .. getValue(self.pointA.newX))
        setFieldText(self.pointA.activeEntryY, self.bodyName ..".y" ..getValue(self.pointA.newY))
      else
        -- print( self.pointA.oriX,  self.pointA.oriX, self.pointA.newX, self.pointA.newY)
        local editorWidth, editorHeight = getEditorOffsets()
        if self.pointA.newX == nil then
          setFieldText(self.pointA.activeEntryX, self.pointA.oriX - editorWidth)
        else
          setFieldText(self.pointA.activeEntryX, self.pointA.newX - editorWidth)
        end
        if self.pointA.newY == nil then
          setFieldText(self.pointA.activeEntryY, self.pointA.oriY - editorHeight)
        else
          setFieldText(self.pointA.activeEntryY, self.pointA.newY - editorHeight)
        end
      end
      self.pointA:setValueXY(self.pointA.newX or self.pointA.oriX, self.pointA.newY or self.pointA.oriY)
    end
  else -- cancel
    -- tracePopup("cancel", self.pointA)
    local resetX = self.pointA.dragStartX or self.pointA.oriX
    local resetY = self.pointA.dragStartY or self.pointA.oriY
    self.pointA:setValueXY(resetX, resetY)
    if self.pointA.otherPoint and self.pointA.otherPoint.group then
      self.pointA.otherPoint.group:toFront()
    end
  end
  if self.pointA then
    self.pointA.newX = nil
    self.pointA.newY = nil
    self.pointA.dragStartX = nil
    self.pointA.dragStartY = nil
  end
  transition.to( group, { time=transitionTime, alpha=0.0, onComplete= function()
    -- print("tapEnded")
    self:tapEnded()
  end })

  return true
end

function M:tapEnded()
  for i, obj in next, self.objs do
    obj:removeEventListener("tap", obj.tap )
    obj.rect:removeEventListener("mouse", mouseOver)
  end
end

local function createButton(params)
  options.parent = params.group
  options.text = params.text
  options.x = params.x
  options.y = params.y

  local obj = display.newText(options)
  --obj.anchorY=0.5
  obj.eventName = params.eventName
  -- obj.anchorX =0

  local rect = display.newRoundedRect(obj.x, obj.y, 40, obj.height + 2, 10)
  params.group:insert(rect)
  params.group:insert(obj)
  rect:setFillColor(0, 0, 0.8)
  obj.rect = rect
  -- Attach mouseOver effect
  -- rect.anchorX = 0
  return obj
end

function M:pos(theX, theY) -- pos from dragger:onDown, pass it to Popup
  group:pos(theX,theY)
end

function M:on(theX, theY, useMulti) -- on from dragger:onDown, pass it to Popup
  if self.pointA and self.pointA.group then
    self.pointA.dragStartX = self.pointA.group.x
    self.pointA.dragStartY = self.pointA.group.y
    self.pointA.newX = nil
    self.pointA.newY = nil
  end
  -- tracePopup("open", self.pointA)
  group:on(theX, theY, useMulti)
end

function M:text(theText) -- text from  dragger:onDown, pass it to Popup
  group:text(theText)
end

function M:off(dragger)
  -- print("Dragger OFF")
  -- print("self.pointA", self.pointA)

  for i, obj in next, self.objs do
    obj.tap = function(event)
      -- print(self.pointA)
      -- print(obj.eventName)
      self:tap(event, obj)
      return true
    end
    obj:addEventListener("tap", obj.tap )
    obj.rect:addEventListener("mouse", mouseOver)
  end
end

function M:onMove( x, y)
  self.pointA.newX = x
  self.pointA.newY = y
  -- tracePopup("move", self.pointA)
end

M.new = function(pointA)
  local instance = {}

  local saveButton = createButton {
    group = group,
    text = "Save",
    x = 45,
    y = 30,
    eventName = "popup.save"
  }

  local cancelButton = createButton {
    group = group,
    text = "Cacnel",
    x = 85,
    y = 30,
    eventName = "popup.cancel"
  }

  instance.objs = {saveButton, cancelButton}
  instance.pointA = pointA -- Initialize this explicitly for tap event
  -- print( pointA.oriX,  pointA.oriX, pointA.newX, pointA.newY)

  return setmetatable(instance, {__index = M})
end

return M