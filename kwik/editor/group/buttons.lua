local current = ...
local parent,  root, M = newModule(current)
--
local App = require("Application")

local Props = {
  name = "group",
  commandClass = "group",
  eventName = "selectGroup",
  model = {
      {name="add",   label="->"},
      {name="remove",   label="<-"},
      {name="save",   label="Save"},
      {name="cancel", label="Cancel"}}
}

local M = require(root.."parts.baseButtons").new(Props)

function M:init(UI, leftX, rightX, y)
  self.objs = {}
  if rightX == nil then
    self.leftX = leftX
    self.rightX = leftX
  else
    self.leftX = leftX
    self.rightX = rightX
  end
  self.y = y
  local app = App.get()
  for i = 1, #self.model do
    local entry = self.model[i]
    app.context:mapCommand(
      "editor."..self.commandClass.."." .. entry.name,
      "editor.group.controller." .. entry.name
    )
  end
end

function M:create(UI)
  M:_create(UI)
  local buttonYOffset = 14
  local leftInset = 12
  local rightInset = -12

  self.model[1].obj.x = self.leftX + leftInset
  self.model[1].obj.y = self.y + buttonYOffset
  self.model[1].obj.rect.x = self.leftX + leftInset
  self.model[1].obj.rect.y = self.y + buttonYOffset
  self.model[2].obj.x = self.rightX + rightInset
  self.model[2].obj.y = self.y + buttonYOffset -- self.model[1].obj.height
  self.model[2].obj.rect.x = self.rightX + rightInset
  self.model[2].obj.rect.y = self.y + buttonYOffset
  self.group:toFront()
  self:hide()
end

return M
