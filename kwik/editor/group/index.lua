
local name = ...
local parent,root = newModule(name)

local model = {
  id ="group",
  props = {
    {name="name", value="group-new"},
  }
}

--
local layersbox        = require(parent.."layersbox")
local layersTable      = require(parent.."layersTable")
-- local propsTable       = require(parent.."propsTable")

local selectbox      = require(parent .. "groupTable")
local classProps    =  require(root.."parts.baseProps").new()
-- local actionbox = require(root..".parts.actionbox")
-- this set editor.timer.save, cacnel
local buttons       = require(parent.."buttons")

local controller = require(parent.."controller")
local M = require(root.."parts.baseClassEditor").new(model, controller)

M.x = display.contentCenterX
M.y = 55

local function getAppAreaBounds(UI)
  local baseDesignWidth = 480
  local baseContentWidth = 960
  local safeWidth = display.safeActualContentWidth or display.actualContentWidth or display.contentWidth
  local simulatorScale = math.max(1, math.floor((safeWidth / baseContentWidth) + 0.5))
  local designWidth = baseDesignWidth * simulatorScale
  local safeLeft = display.contentCenterX - safeWidth * 0.5
  local appWidth = math.min(designWidth, safeWidth)
  local appLeft = safeLeft + (safeWidth - appWidth) * 0.5
  return appLeft, appLeft + appWidth
end

function M:init(UI)
  controller.view  = self
  self.UI               = UI
  self.group            = display.newGroup()
  local appLeft, appRight = getAppAreaBounds(UI)
  local leftPanelX = math.max(display.screenOriginX or 0, appLeft - 20)
  local rightTableX = appRight + 8
  local rightPropsX = appRight + 48
  --
  selectbox:init(UI, 4, self.y)
  classProps:init(UI, rightPropsX, display.contentCenterY,  self.width, self.height)
  classProps.option.width = 54
  classProps.model = model.props
  classProps.type  = current

  classProps:setValue{name="group-1"}
  --
  -- actionbox:init(UI)
  -- group specific UI
  layersbox:init(UI, leftPanelX, self.y, nil, nil, "layer")
  layersTable:init(UI, rightTableX, self.y )
  buttons:init(UI, leftPanelX, rightTableX, self.y-20)
  --
  controller:init{
    selectbox      = selectbox,
    classProps    = classProps,
    -- actionbox = actionbox,
    --
    layersbox     = layersbox,
    layersTable   = layersTable,
    buttons       = buttons,
  }

  controller.view = self

  selectbox.useClassEditorProps = function()  return controller:useClassEditorProps() end
  selectbox.classEditorHandler = function(decoded, index)
    -- print("@@@@@@@@@@@")
  end

end

--remove them from layersbox
local check = function(parent, name)
  -- let's remove entries of tableData from boxData
  --    layers = ["GroupA.Ellipse", "GroupA.SubA.Triangle"]
  print(parent, name)
  local workTable = controller.workTable
  for i=1, #workTable do
    local _name = workTable[i]
    if parent then
      if parent .."."..name == _name then
        return true
      end
      print("@", parent, name, _name)
    elseif name == _name then
      print("@", name, _name)
      return true
    end
  end
  return false
end

function controller.iterator(entries, parent, nLevel)
  for i, v in next, entries do
    --local parent = nil
    local name = v.name

    v.isFiltered = check(parent, name)
    local children = v["layers"..nLevel]
    if children and #children>0 then
        if parent then
          controller.iterator(children, parent.."."..name, nLevel+1)
        else
          controller.iterator(children, name, nLevel+1)
        end
    end
  end
end


return M
