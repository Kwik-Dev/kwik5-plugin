local M = require("com.gieson.PopUp")
M.rectTool = nil
M.pendingAction = nil
M.pendingConfirm = nil
M.mainButtons = {}
M.confirmButtons = {}

local options = {
  text = "",
  font = native.systemFont,
  fontSize = 10,
  align = "left"
}

local function setButtonVisible(button, isVisible)
  if button and button.rect then
    button.isVisible = isVisible
    button.rect.isVisible = isVisible
  end
end

local function runAction(eventName)
  if eventName == "popup.save" then
    M.rectTool:save()
  elseif eventName == "popup.move" then
    M.rectTool:move()
  elseif eventName == "popup.scale" then
    M.rectTool:scale()
  elseif eventName == "popup.rotate" then
    M.rectTool:rotate()
  elseif eventName == "popup.cancel" then
    M.rectTool:cancel()
  end
end

function M:setMainMode()
  self.pendingAction = nil
  self.pendingConfirm = nil
  for i = 1, #self.mainButtons do
    setButtonVisible(self.mainButtons[i], true)
  end
  for i = 1, #self.confirmButtons do
    setButtonVisible(self.confirmButtons[i], false)
  end
end

function M:setConfirmMode(eventName)
  if type(eventName) == "table" then
    self.pendingConfirm = eventName
    self.pendingAction = eventName.eventName
  else
    self.pendingAction = eventName
    self.pendingConfirm = {
      eventName = eventName
    }
  end
  for i = 1, #self.mainButtons do
    setButtonVisible(self.mainButtons[i], false)
  end
  for i = 1, #self.confirmButtons do
    setButtonVisible(self.confirmButtons[i], true)
  end

  local message = self.pendingConfirm.message
  if not message then
    local action = self.pendingAction == "popup.save" and "Save" or "Cancel"
    message = "Are you sure? "..action
  end
  self:text(message)
end

function M:confirmApply(onYes, onNo)
  self:setConfirmMode({
    message = "Apply changes?",
    onYes = onYes,
    onNo = onNo
  })
end

local function tap(event)
  print("tap")
  if event.eventName == "popup.confirm.no" then
    local pendingConfirm = M.pendingConfirm
    M:setMainMode()
    if pendingConfirm and pendingConfirm.onNo then
      pendingConfirm.onNo()
    end
  elseif event.eventName == "popup.confirm.yes" then
    local pendingConfirm = M.pendingConfirm
    local pendingAction = M.pendingAction
    M:setMainMode()
    if pendingConfirm and pendingConfirm.onYes then
      pendingConfirm.onYes()
    else
      runAction(pendingAction)
    end
  elseif event.eventName == "popup.save" or event.eventName == "popup.cancel" then
    M:setConfirmMode({
      eventName = event.eventName,
      message = event.eventName == "popup.save" and "Are you sure? Save" or "Are you sure? Cancel"
    })
  else
    runAction(event.eventName)
  end
  return true
end

local function createButton(params)
  options.parent = M.group
  options.text = params.text
  options.x = params.x
  options.y = params.y

  local obj = display.newText(options)
  --obj.anchorY=0.5
  obj.tap = tap
  obj.eventName = params.eventName
  obj:addEventListener("tap", obj )
  -- obj.anchorX =0

  local rect = display.newRoundedRect(obj.x, obj.y, 40, obj.height + 2, 10)
  M.group:insert(rect)
  M.group:insert(obj)
  rect:setFillColor(0, 0, 0.8)
  obj.rect = rect
  -- rect.anchorX = 0
  return obj
end

function M:pos(x, y)
  self.group.x = x
  self.group.y = y
end

function M:create(rectTool)
  self.rectTool = rectTool
  self.group = display.newGroup()
  self.mainButtons = {}
  self.confirmButtons = {}

  self.mainButtons[#self.mainButtons+1] = createButton {
    text = "Save",
    x = 45,
    y = 30,
    eventName = "popup.save"
  }

  self.mainButtons[#self.mainButtons+1] = createButton {
    text = "Move",
    x = 85,
    y = 30,
    eventName = "popup.move"
  }

  self.mainButtons[#self.mainButtons+1] = createButton {
    text = "Scale",
    x = 125,
    y = 30,
    eventName = "popup.scale"
  }

  self.mainButtons[#self.mainButtons+1] = createButton {
    text = "Rotate",
    x = 175,
    y = 30,
    eventName = "popup.rotate"
  }

  self.mainButtons[#self.mainButtons+1] = createButton {
    text = "Cancel",
    x = 225,
    y = 30,
    eventName = "popup.cancel"
  }

  self.confirmButtons[#self.confirmButtons+1] = createButton {
    text = "Yes",
    x = 105,
    y = 30,
    eventName = "popup.confirm.yes"
  }

  self.confirmButtons[#self.confirmButtons+1] = createButton {
    text = "No",
    x = 145,
    y = 30,
    eventName = "popup.confirm.no"
  }

  self:setMainMode()
end

function M:destroy()
  if self.group then
    self.group:removeSelf()
    self.group = nil
  end
  self.pendingAction = nil
end

return M
