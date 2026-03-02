local current = ...
local parent,  root = newModule(current)
--
local model      = require(parent.."model")

local selectbox      = require(root.."parts.selectbox")
local classProps    = require(root.."parts.classProps")
local actionbox = require(root.."parts.actionbox")
local buttons       = require(root.."parts.buttons")

local controller = require(root.."controller.index").new(model.id)
--
controller:init{
  selectbox      = selectbox,
  classProps    = classProps,
  actionbox = actionbox,
  buttons       = buttons,
}
--
-- function controller:useClassEditorProps()
-- end

local M          = require(root.."parts.baseClassEditor").new(model, controller)

local function getPanelAnchorX()
  local panelRightExtent = 233
  local rightPadding = 8
  return display.contentWidth - (panelRightExtent + rightPadding)
end

M.x				= getPanelAnchorX()
M.y				= 20
-- M.y				= (display.actualContentHeight-1280/4 )/2
M.width = 80
M.height = 16
--
function M:init(UI)
  self.UI = UI
  self.x = getPanelAnchorX()
  self.group = display.newGroup()
  -- UI.editor.viewStore = self.group

  selectbox     : init(UI, self.x, self.y)
  -- selectbox:init(UI, self.x, self.y, self.width/2, self.height)
  classProps:init(UI, self.x + self.width, self.y,  self.width, self.height)
  classProps.model = self.model.props
  classProps.type  = current

  --
  -- print("@@@@@", classProps.x + self.width*2, classProps.y)
  actionbox:init(UI, self.x+ self.width, display.contentCenterY)
  buttons:init(UI)

  UI.useClassEditorProps = function() return controller:useClassEditorProps() end

  --
  self.controller:init()
  self.controller.view = self
end
--
return M
