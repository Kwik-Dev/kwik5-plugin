local M = {}

local util = require(kwikGlobal.ROOT.."lib.util")
local option, newText = util.newTextFactory {
  text = "",
  x    = 0,
  y    = 100,
  width    = 200,
  height   = 30,
  fontSize = 12,
}

M.model = {
  top = {value=false},
  bottom = {value=false},
  left = {value=false},
  right = {value=false}
}

M.x = display.contentCenterX
M.y = 22
M.width = 80
M.height = 40
M.buttons = {"Continue",  "CANCEL"}

local function setValue(checkboxGroup, value)
  if value == "top" then
    checkboxGroup.top.value = true
  end
  if value == "buttom" then
    checkboxGroup.bottom.value = true
  end
  if value == "left" then
    checkboxGroup.left.value = true
  end
  if value == "right" then
    checkboxGroup.right.value = true
  end
  if value == "topLeft" then
    checkboxGroup.top.value = true
    checkboxGroup.left.value = true
  end
  if value == "topRight" then
    checkboxGroup.top.value = true
    checkboxGroup.right.value = true
  end
  if value == "buttomLeft" then
    checkboxGroup.bottom.value = true
    checkboxGroup.left.value = true
  end
  if value == "bottomRight" then
    checkboxGroup.bottom.value = true
    checkboxGroup.right.value = true
  end
end

local function getValue(checkboxGroup)
  local value
  if checkboxGroup.top.value then
      value = "top";
  end
  if checkboxGroup.bottom.value then
      value = "bottom";
  end
  if checkboxGroup.left.value then
      value = "left";
  end
  if checkboxGroup.right.value then
      value = "right";
  end
  if checkboxGroup.top.value and checkboxGroup.left.value then
      value = "topLeft";
  end
  if checkboxGroup.top.value and checkboxGroup.right.value then
      value = "topRight";
  end
  if checkboxGroup.bottom.value and checkboxGroup.left.value then
      value = "bottomLeft";
  end
  if checkboxGroup.bottom.value and checkboxGroup.right.value then
      value = "bottomRight";
  end
  return value
end
--
function M:create(callback, value)
  -- print(debug.traceback())
  self.callback = callback
  -- buttons
  self.buttonObjs = {}
  if callback then
    for i, v in next, self.buttons do
      local _option = {}
      _option.y = self.y + 50
      _option.text = v
      local obj = display.newText(_option)
      obj:setFillColor(1,1,1)
      if i > 1 then
        obj.x = self.buttonObjs[i-1].contentBounds.xMax + obj.width/2 + 10
      else
        obj.x = self.x
      end
      obj:addEventListener("tap", function(event)
        -- print("@", self.obj.field.text)
        if event.target.text == "CANCEL" then
          if callback then
            callback("cancel")
          end
          self:destroy()
        else
          if callback then
            -- calls the callback function with checkboxes value
            callback(getValue(self.checkboxGroup))
            --
            for i, _obj in next, self.buttonObjs do
              _obj.isVisible = false
            end

          end
        end
      end)
      self.buttonObjs[#self.buttonObjs + 1 ] = obj
    end
  end

  ---[[
  --
  -- create a display group container and the title text
  self.obj = display.newGroup()
  option.x = self.x
  option.y = self.y + 20
  option.text = "Simple Responsive Checkbox"
  self.obj.field = newText(option)
  self.obj.field:setFillColor(0.2)

  -- create checkboxes for top, bottom, left, right
  local widget = require("widget")
  local order = { "top", "bottom", "left", "right" }
  local spacingX = 24
  -- local spacingY = 28
  local baseX = self.x -100
  -- local baseY = (option.y or (self.y + 20)) + 24

  --
  setValue(self.model, value)
  --

  for i, key in ipairs(order) do
    local rowX = baseX + spacingX
    -- local rowY = baseY + (i - 1) * spacingY

    local switch = widget.newSwitch({
      style = "checkbox",
      id = key,
      initialSwitchState = self.model[key] and self.model[key].value == true,
      onPress = function(event)
        self.model[key].value = event.target.isOn
      end
    })
    switch.x, switch.y = rowX, self.y + 30
    switch:scale(0.5, 0.5)
    -- switch.x, switch.y = self.x, rowY
    self.obj:insert(switch)

    local label = display.newText({
      text = key,
      x = switch.x + switch.width * 0.5 + 8,
      y = switch.y,
      font = native.systemFont,
      fontSize = option.fontSize or 12,
      align = "left"
    })
    baseX = label.x + label.width -- because align = "left"
    label.anchorX = 0
    label:setFillColor(0.2)
    self.obj:insert(label)
  end


  -- keep compatibility with getValue(self.checkboxGroup)
  self.checkboxGroup = self.model
  self.isOn = true
  --]]

end

function M:getValue()
  if self.obj and self.obj.field then
    self.lastValue = self.obj.field.text
  end
  return self.lastValue
end

function M:continue(value)
    self.obj.field.text = value
    self.lastValue = value
    self.callback(value)
    -- self:destroy()
    self.isOn = false
end

function M:hide()
  if self.obj then
    self.obj.isVisible = false
    self.obj.field.isVisible = false
  end
  if self.buttonObjs then
    for i, obj in next, self.buttonObjs do
      obj.isVisible = false
    end
  end
  self.isOn = false
end

function M:show()
  -- print(debug.traceback())
  if self.obj then
    self.obj.field.isVisible = true
    self.obj.isVisible = true
  end
  if self.buttonObjs then
    for i, obj in next, self.buttonObjs do
      obj.isVisible = true
    end
  end
  self.isOn = true
end

function M:didShow()
  -- print("#didShow")
  -- self:show()
end

function M:didHide()
  self:hide()
end

function M:destroy()
  -- print(debug.traceback())
  if self.obj then
    self.obj.field:removeSelf()
    self.obj:removeSelf()
    for i, obj in next, self.buttonObjs do
      obj:removeSelf()
    end
    self.obj = nil
  end
  self.isOn = false
end

return M