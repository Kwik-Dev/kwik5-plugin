local name = ...
local parent,root, M = newModule(name)
-- local actionbox = require(root.."parts.actionbox")
--
local archInfo = system.getInfo("architectureInfo")
local isWindows = archInfo == "x86" or archInfo == "x64" or
                 archInfo == "IA64" or archInfo == "ARM"


local buttons = require(kwikGlobal.ROOT.."editor.parts.buttons")
local buttonContext = require(parent.."buttonContext")
local layerTableCommands = require(kwikGlobal.ROOT.."editor.parts.layerTableCommands")
local editorUtil = require(kwikGlobal.ROOT.."editor.util")
local libUtil    = require(kwikGlobal.ROOT.."lib.util")

function M:onKeyEvent(event)
  libUtil.onKeyEvent(self, event)
  -- Keyboard path to the same delete controller: right-click is not dependable on
  -- every macOS/Solar2D combination, and a selected row can always be deleted.
  if event.phase == "down" and (event.keyName == "delete" or event.keyName == "backspace") then
    local target = self.lastTarget
    if target and target.action then
      self.UI.scene.app:dispatchEvent {
        name = "editor.action.delete",
        action = target.action,
        class = "action",
        UI = self.UI
      }
      return true
    end
  end
end

function M:mouseHandler(event)
  if editorUtil.isContextMenuClick(event) and event.target.isSelected then
    -- print("@@@@selected")
    local posX, posY = editorUtil.getActionContextMenuPosition(event.target, event)
    buttons:showContextMenu(posX, posY,  {class="action", selections=self.selections})
  else
    -- print("@@@@not selected")
  end
  return true
end

function M:selectHandler(target)
  local UI = self.UI
  layerTableCommands.clearSelections(self, "action")
  if self.controlDown then
    -- print("controlDown")
    layerTableCommands.multiSelections(self, target)
    UI.editor.selections = self.selections
    -- print("%%%%", #self.selections)
  elseif self.altDown then
    self.lastTarget = target
    self.UI.scene.app:dispatchEvent {
      name = "editor.action.selectAction",
      action = target.action,
      UI = self.UI
    }
    layerTableCommands.singleSelection(self, target)

  else
    self.lastTarget = target
    -- print("setActiveProp", target.action)
    if layerTableCommands.singleSelection(self, target, true) then -- isNotLayer == true
      if self.actionbox then
        self.actionbox:setActiveProp(target.action) -- nil == activeProp
        self.actionbox = nil
        self:hide()
      end
    else
      print("WARNING: setting activeProp")
      -- self:hide()
    end
  end
  buttonContext:hide()
  -- buttons:hide()
end
-- edit button
function M:editHandler(target)
  -- print("editHandler")
  if self.lastTarget then
    -- print("", self.lastTarget.action)
    self.UI.scene.app:dispatchEvent {
      name = "editor.action.selectAction",
      action = self.lastTarget.action,
      UI = self.UI
    }
  end
end

function M:attachHandler(target)
  if self.lastTarget then
    if layerTableCommands.showLayerProps(self, self.lastTarget) then
       print("TODO show action props")
       if layerTableCommands.singleSelection(self, self.lastTarget) and self.actionbox then
         self.actionbox:setActiveProp(self.lastTarget.action) -- nil == activeProp
         self.actionbox = nil
       end
    end
  end
end

function M:newHandler(target)
  self.UI.scene.app:dispatchEvent {
    name = "editor.action.selectAction",
    action = {},
    isNew = true,
    UI = self.UI
  }
end

return M