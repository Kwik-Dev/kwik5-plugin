local name = ...
local parent = name:match("(.-)[^%.]+$")
local util    = require(kwikGlobal.ROOT.."editor.util")
local libUtil = require(kwikGlobal.ROOT.."lib.util")
local layerTableCommands = require(kwikGlobal.ROOT.."editor.parts.layerTableCommands")
local keyEventManager = require("editor.keyEventManager")

local archInfo = system.getInfo("architectureInfo")
local isWindows = archInfo == "x86" or archInfo == "x64" or
                 archInfo == "IA64" or archInfo == "ARM"

local M = {
  model = {},
  selections = {}
}

local function onKeyEvent(event)
  libUtil.onKeyEvent(M, event)
end

function M:didShow(UI)
  keyEventManager.register("linkboxMulti", onKeyEvent, 1)
  self:_didShow(UI)
end
--
function M:getValue()
  return self.objs
end
--
function M:getSelections()
  return self.selections
end

--
function M:didHide(UI)
  keyEventManager.unregister("linkboxMulti")
  self:_didHide(UI)
end

function M:commandHandler(eventObj, event)
  -- print(event.phase)
  if event.phase == "began" or event.phase == "moved" then
    return
  end

  util.setSelection(self, eventObj)
  layerTableCommands.showFocus(self)
  -- local target = eventObj -- or event.target
  -- --
  -- if not self.controlDown then
  --   self.selection = target
  --   for i = 1, #self.selections do
  --     if self.selections[i].rect then
  --       self.selections[i].rect:setFillColor(0.8)
  --     end
  --   end
  --   self.selections = {target}
  --   target.isSelected = true
  --   target.rect:setFillColor(0,1,0)
  -- else -- mutli selections
  --   if not target.isSelected then
  --     self.selections[#self.selections + 1] = target
  --     target.isSelected = true
  --   end
  --   --target:setFillColor(1)
  --   target.rect:setFillColor(0, 1, 0)
  -- end

  return true

end

return M