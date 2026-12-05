local name = ...
local parent, root = newModule(name)
--
local M = {}
M.enableFillColor = true
--
local util = require(kwikGlobal.ROOT.."lib.util")
local yaml = require("server.yaml")
local editorUtil = require(kwikGlobal.ROOT.."editor.util")

local yamlArray = {}
local yamlHash = {}

function M._yamlValue(k, v, params)
  local value = nil
  local yamltype = nil
  local key = k
  if k == "name" then
    key = "_name"
  elseif k == "target" then
    key = "_target"
  elseif k == "type" then
    key = "_type"
  elseif k == "filename" then
    key = "_file"
  elseif key == "flipSet" then
    key = "flip." .. params.flip
    value = yaml.getYaml(v[params.flip])
    yamlHash[key] = true
  end

  if value == nil then
    if type(v) == "table" and v ~= NIL then
      -- value = '[a, b, c]'
      -- value = '{ image: blackfire/blackfire, context: ./workspace, tty: true }'
      -- print('{'..value:sub(1, value:len()-1)..'}')
      -- local test = '{ yEnd: 0, yStart: 0, xStart: 0, xEnd: 0 }'
      --test = '{ image: blackfire/blackfire, context: ./workspace, tty: true }'
      -- for k, v in pairs (yaml.eval('{ '..value..' }')) do
      -- for k, v in pairs (yaml.eval(test)) do
      -- print(k, v, type(v))
      -- end
      if key:find("color") or key:find("Color") then
        print(v[1], v[2], v[3], v[4])
        if v[4] == nil then
          value, yamltype =
            yaml.getYaml(
            {math.floor(v[1] * 255), math.floor(v[2] * 255), math.floor(v[3] * 255)}
          )
        else
          value, yamltype =
            yaml.getYaml(
            {math.floor(v[1] * 255), math.floor(v[2] * 255), math.floor(v[3] * 255), math.ceil(v[4] * 1000) / 1000}
          )
        end
      elseif key == "boundaries" then
        value, yamltype = yaml.getYaml({v.xMin, v.xMax, v.yMin, v.yMax})
      else
        value, yamltype = yaml.getYaml(v)
      end
      if yamltype == "array" then
        yamlArray[key] = true
      else
        yamlHash[key] = true
      end
    else
      value = v
    end
  end
  return value
end
--
local keySets =
  table:mySet {
  "init",
  "create",
  "destroy",
  "didShow",
  "didHide",
  "getProps",
  "layerProps",
  "oriAlpha",
  "align",
  "dummy",
  "new",
  "newInstance",
  "children"
}

function M.filter(k)
  return keySets[k]
end

local function tapListenerNumFrames(event, classProps)
    if  classProps.class == "sprite" then
      local wObj = classProps:getObj("sheetContentWidth")
      local hObj = classProps:getObj("sheetContentHeight")
      if not wObj or not wObj.field or not hObj or not hObj.field then
        -- classProps is the shared editor.parts.classProps table, so it can be
        -- bound to another class editor's widgets (page/group/action/...) while
        -- this listener runs. Nothing to update, and no error.
        return
      end
      local w = wObj.field.text
      local h = hObj.field.text
      --local w, h = classProps:showThumnail(event.target.field.text)
      classProps:updateSheetInfo(w, h)
    end
end
-- url or _filename or sheetInfo
local function tapListenerURL(event, classProps)
  local UI = classProps.UI
  if event.target.class == "path" then
    -- print(event.target.class)
    local path = system.pathForFile("App/" .. UI.book .. "/assets/" .. UI.page)
    local tfd = require("plugin.tinyfiledialogs")
    --
    -- https://ggcrunchy.github.io/corona-plugin-docs/DOCS/tinyfiledialogs/api.html#Functions
    --
    print("tapListenerURL", path)
    local pathFile =
      tfd.openFileDialog(
      {
        title = "select .json",
        default_path_and_file = path,
        filter_description = "json path data"
        -- filter_patterns = {"*.json"},
      }
    )
    if pathFile then
      -- print("", pathFile)
      local filename = pathFile:sub(path:len())
      event.target.field.text = filename
    end
  else -- sprite?
    local assetEditor = require(kwikGlobal.ROOT.."editor.asset.index")
    local assetTable = require(kwikGlobal.ROOT.."editor.asset.assetTable")
    local assetButtons = require(kwikGlobal.ROOT.."editor.asset.buttons")
    assetTable.lastClass = nil
    assetEditor.controller:show()
    local selectors = require(parent .. "selectors")
    selectors.assetsSelector:show()
    -- hide layerTable
    local layerTable = require(parent .. "layerTable")
    layerTable:hide()
    -- print("@@@", event.target.class)
    -- printKeys(event.target)
    local class = event.target.class or UI.editor.currentClass
    if class == "particles" then
      selectors.assetsSelector:onClick(true, class) --videos,audios, sprites..
    else
      -- printKeys(event.target)
      selectors.assetsSelector:onClick(true, class .. "s") --videos,audios, sprites..
    end
    assetTable:setClassProps(classProps)
    assetButtons:hide()
  end
end

-- layer

local function tapListenerLayer(event, classProps)
  local UI = classProps and classProps.UI
  -- print("[TRACE][basePropsControl.tapListenerLayer]", "prop", event and event.target and event.target.text or "nil", "activeProp", classProps and tostring(classProps.activeProp) or "nil", "self.class", classProps and tostring(classProps.class) or "nil", "currentClass", UI and UI.editor and tostring(UI.editor.currentClass) or "nil", "currentLayer", UI and UI.editor and tostring(UI.editor.currentLayer) or "nil")
  local selectors = require(parent .. "selectors")
  local layerTable = require(parent .. "layerTable")
  layerTable:setClassProps(classProps)

  if layerTable.group or (UI and UI.editor and UI.editor.rootGroup and UI.editor.rootGroup.layerTable) then
    layerTable:show()
    if layerTable.group then
      layerTable.group:toFront()
    elseif UI and UI.editor and UI.editor.rootGroup and UI.editor.rootGroup.layerTable then
      UI.editor.rootGroup.layerTable:toFront()
    end
    --return
  end

  selectors.componentSelector:onClick(true, "layerTable", true)

  if UI and UI.editor and UI.editor.layerStore and UI.scene and UI.scene.model and UI.scene.model.components then
    UI.editor.layerStore:set{
      isActiveProp = true,
      value = UI.scene.model.components.layers
    }
  end

  if layerTable.group then
    layerTable:show()
    layerTable.group:toFront()
  end
end

-- variable
local function tapListenerVariable(event)
  local selectors = require(parent .. "selectors")
  selectors.componentSelector:onClick(true, "variableTable", true)
end

-- valueType
local function tapListenerValueType(event)
  local radioGroup = require(kwikGlobal.ROOT.."editor.variable.classProps")
  radioGroup:showRadioGroup(event)
end

-- group
local function tapListenerGroup(event)
  local selectors = require(parent .. "selectors")
  selectors.componentSelector:onClick(true, "groupTable", true)
end

local function tapListenerShape(event)
  -- print("action tap listener")
  local actionEditor = require(kwikGlobal.ROOT.."editor.action.index")
  actionEditor:showActionTable(event.actionbox)
end

-- posXY
local pointA = require(kwikGlobal.ROOT.."editor.animation.pointA")
local pointB = require(kwikGlobal.ROOT.."editor.animation.pointB")
local anchorPopupController = require(kwikGlobal.ROOT.."editor.parts.anchorPopupController")
local valuePopupController = require(kwikGlobal.ROOT.."editor.parts.valuePopupController")
--
local function tapListenerPosXY(event, classProps)
  -- print("show pointA pointB with popup", event.target.text)
  if not (event and event.target and event.target.text and classProps and classProps.objs) then
    return
  end
  local objX, objY = event.target, nil
  local name = event.target.text:gsub("_x", "_y")
  for i, v in next, classProps.objs do
    if name == v.text then
      objY = v
      break
    end
  end

  if not (objX and objX.field and objY and objY.field) then
    return
  end

  local bodyA, bodyB, type = classProps.objs[1], classProps.objs[2], classProps.objs[3]
  local UI = classProps.UI
  if not (UI and UI.sceneGroup) then
    return
  end
  -- use bodyB
  if objX.text:find("B") ~= nil or (type and type.field.text == "wheel") then
    if objX.field.text:len() > 0 and bodyB and bodyB.field and bodyB.field.text and bodyB.field.text:len() > 0 then
      -- pointA:setValue(objX.field.text)
      -- print("", objX.field.text)
      local obj = UI.sceneGroup[bodyB.field.text]
      if obj == nil then
        print("WARNING: tapListenerPosXY bodyB object is nil", bodyB.field.text)
        return
      end
      -- for k, v in pairs(UI.sceneGroup) do print("", k) end
      local x = objX.field.text:gsub(bodyB.field.text .. ".x", tostring(obj.x))
      local y = objY.field.text:gsub(bodyB.field.text .. ".y", tostring(obj.y))
      pointB:setBodyName(bodyB.field.text)
      pointB:setValueXY(x, y)
      pointB:setActiveEntry(objX, objY)
    end
  else -- use bodyA
    if objX.field.text:len() > 0 and bodyA and bodyA.field and bodyA.field.text and bodyA.field.text:len() > 0 then
      -- pointA:setValue(objX.field.text)
      -- print("", objX.field.text)
      local obj = UI.sceneGroup[bodyA.field.text]
      if obj == nil then
        print("WARNING: tapListenerPosXY bodyA object is nil", bodyA.field.text)
        return
      end
      -- for k, v in pairs(UI.sceneGroup) do print("", k) end
      local x = objX.field.text:gsub(bodyA.field.text .. ".x", tostring(obj.x))
      local y = objY.field.text:gsub(bodyA.field.text .. ".y", tostring(obj.y))
      pointA:setBodyName(bodyA.field.text)
      pointA:setValueXY(x, y)
      pointA:setActiveEntry(objX, objY)
    end
  end
end

function M.hideAnchorPopup(classProps)
  anchorPopupController.hide(classProps)
  valuePopupController.hide(classProps)
end

M.destroyAnchorPopup = function(classProps)
  anchorPopupController.destroy(classProps)
  valuePopupController.destroy(classProps)
end

local function tapListenerAnchor(event, classProps)
  anchorPopupController.show(event, classProps)
end

local function tapListenerValuePopup(event, classProps)
  valuePopupController.show(event, classProps)
end

-- color
local colorPicker = require("colorPicker")
local converter = require("convertcolor")
local eyedropper = require(kwikGlobal.ROOT.."editor.picker.eyedropper")
---
local function tapListenerColor(event)
  -- print("tap", event.numTaps)
  local obj = event.target
  --
  local function pickerListener(r, g, b, a)
    -- print(r, g, b, a)
    -- print("#"..converter.tohex(r)..converter.tohex(g)..converter.tohex(b))
    -- print(converter.tohex(r, g, b))
    local RGB = {math.floor(r * 255), math.floor(g * 255), math.floor(b * 255)}
    if obj.fieldAlpha then
      obj.field.text = M._yamlValue("color", RGB)
      obj.fieldAlpha.text = a
    else
      -- obj.field.text = M._yamlValue("color", {RGB[1],RGB[2], RGB[3], a})
      obj.field.text = M._yamlValue("color", {r, g, b, a})
    end
    if M.enableFillColor and obj.targetObject and obj.targetObject.enableFillColor then
      obj.targetObject:setFillColor(r, g, b, a)
    end
  end

  if event.numTaps == 2 then
    eyedropper:create(pickerListener)
    eyedropper:show()
  else
    local fieldText = obj.field.text
    if fieldText == "" or fieldText == nil then
      fieldText = "1,1,1,1"
    end
    print("@@@@", fieldText)
    local value = "[ " .. fieldText .. " ]"
    value = yaml.eval(value)
    --
    local json = require("json")
    --print(obj.text, json.encode(value))
    if obj.fieldAlpha then
      -- print(obj.fieldAlpha.text)
      colorPicker.show(
        pickerListener,
        tonumber(value[1]) / 255,
        tonumber(value[2]) / 255,
        tonumber(value[3]) / 255,
        tonumber(obj.fieldAlpha.text)
      )
    else
      local alpha = 1.0
      if value[4] then
        alpha = tonumber(value[4])
      end
      colorPicker.show(
        pickerListener,
        tonumber(value[1]) / 255,
        tonumber(value[2]) / 255,
        tonumber(value[3]) / 255,
        alpha
      )
    end
  end
end
--
local function tapListenerAudio(event)
  print("audio tap listener")
  local selectors = require(parent .. "selectors")
  selectors.componentSelector:onClick(true, "audioTable", true)

end

-- asset images
--
local imagePicker = require(kwikGlobal.ROOT.."editor.parts.imagePicker")
local App = require(kwikGlobal.ROOT.."controller.Application")

---
local function tapListenerImage(event)
  -- print("tap")
  local obj = event.target
  local book = App.currentName
  --
  local function pickerListener(path)
    local fullpath = path or "App/bookFree/assets/images/canvas/bigCandice.png"
    local splited = editorUtil.split(fullpath, "/")
    local filename = splited[#splited]
    local folder = fullpath:gsub(filename, "")
    obj.field.text = filename
    obj.imageFolder.field.text = folder

    filename = editorUtil.split(filename, ".")

    print(display.imageSuffix )
    local paint = {type = "image"}
    if display.imageSuffix == nil then
      paint.filename = fullpath -- "bookOne/images/bigCandice.png",
    else
      local is2x4x = util.isFile(filename[1] .. display.imageSuffix .. "." .. filename[2])
      if is2x4x then
        paint.filename = filename[1] .. display.imageSuffix .. "." .. filename[2]
      end
    end
    obj.targetObject.fill = paint
  end

  local value = obj.field.text or ""
  imagePicker.show(pickerListener, value, book, obj.page)
end

local function tapListenerReferencePoint(event)
  local referencePoint = require(kwikGlobal.ROOT.."editor.picker.referencePoint")
  local obj = event.target
  referencePoint:create(function(name)
    -- print(name)
    obj.field.text = name
    referencePoint:destroy()
  end)
  referencePoint:show()
end

local function placePickerLeftOfClassProps(event, picker, popupWidth, popupHeight, yOffset, fixedTop)
  local target = event.target
  local margin = 16
  yOffset = yOffset or 24
  local leftEdge = math.max(margin, (target.x or display.contentCenterX) - popupWidth - margin)
  local topEdge

  if fixedTop ~= nil then
    topEdge = math.max(margin, math.min(fixedTop, display.contentHeight - popupHeight - margin))
  else
    topEdge = math.max(margin, math.min((target.y or display.contentCenterY) - yOffset, display.contentHeight - popupHeight - margin))
  end

  picker.x = leftEdge
  picker.y = topEdge
end


local function tapListenerEasing(event)
  local easing = require(kwikGlobal.ROOT.."editor.picker.easing")
  local obj = event.target
  placePickerLeftOfClassProps(event, easing, 320, 460)
  easing:create(UI)
  easing.listener = function(name)
    -- print(name)
    obj.field.text = name
    easing:destroy()
  end
  easing:show()
end

local function tapListenerFilters(event)
  local filters = require(kwikGlobal.ROOT.."editor.picker.filters")
  local obj = event.target
  placePickerLeftOfClassProps(event, filters, 360, 320, 80, 16)
  filters:create(UI)
  filters.listener = function(name)
    -- print(name)
    obj:setValue(name)
    filters:destroy()
  end
  filters:show()
end

local function tapListenerAction(event)
  local buttonContext = require(kwikGlobal.ROOT.."editor.parts.buttonContext")
  local buttons = require(kwikGlobal.ROOT.."editor.parts.buttons")

  local target = event and event.target
  local posX, posY
  if target then
    -- posX, posY = editorUtil.getActionContextMenuPosition(target, event)
    posX, posY = editorUtil.getLayerContextMenuPosition(target, event, buttons)
  else
    posX, posY = (event and event.x or display.contentCenterX), (event and event.y or display.contentCenterY)
  end
  buttonContext:showContextMenu(posX, posY, event.actionbox) -- actionbox
  -- print("action tap listener")
  -- actionEditor:showActionTable(event.actionbox, event.isNew)
  -- local function mouseHandler(event)
  --   -- print("@@@@@ mouseHandler", event.isSecondaryButtonDown )
  --   if event.type == "down" then
  --     if event.isPrimaryButtonDown then
  --         -- print( "Left mouse button clicked." )
  --     elseif event.isSecondaryButtonDown then
  --         -- print( "Right mouse button clicked." )
  --         self.activeProp = event.target.text
  --         buttonContext:showContextMenu(event.x-20, event.y, self) -- actionbox
  --     end
  --   end
  --   return true
  -- end
  -- obj:addEventListener("mouse", mouseHandler)
end


local function tapListenerGotoEffect(event)
  local selector = require(kwikGlobal.ROOT.."editor.picker.gotoSceneEffect")
  local actionCommandPropsTable = require(kwikGlobal.ROOT.."editor.action.actionCommandPropsTable")
  local listener = function(name)
    print(name)
    actionCommandPropsTable:setActiveProp(name)
    selector:destroy()
  end
  selector:create(listener)
  -- filters:show()
end

local function tapListenerGotoName(event)
  local selector = require(kwikGlobal.ROOT.."editor.picker.gotoScenePageName")
  local actionCommandPropsTable = require(kwikGlobal.ROOT.."editor.action.actionCommandPropsTable")
  local listener = function(name)
    print(name)
    actionCommandPropsTable:setActiveProp(name)
    selector:destroy()
  end
  selector:create(listener)
  -- filters:show()
end

local function tapListenerCheckbox(event)
  local checkboxGroup = require(kwikGlobal.ROOT.."editor.picker.checkbox_responsive")
  local obj = event.target
  local listener = function(value)
    -- print(name)
    obj.field.text = value
    checkboxGroup:destroy()
  end
  checkboxGroup:create(listener, obj.field.text)
end

local function tapListenerBoolean(event)
  local obj = event.target
  if obj == nil or obj.field == nil then
    return
  end

  local current = tostring(obj.field.text or ""):lower()
  local toggled = "true"
  if current == "true" then
    toggled = "false"
  end
  obj.field.text = toggled

  if obj.targetObject and obj.text then
    obj.targetObject[obj.text] = toggled == "true"
  end
end

-- used in actionCommandPropsStore:listener
M.CommandForTapSet = table:mySet {"audio", "group", "timer", "variable", "action"}
--
M.handler = {
  url = tapListenerURL,
  layer = tapListenerLayer,
  color = tapListenerColor,
  audio = tapListenerAudio,
  imageFile = tapListenerImage,
  action = tapListenerAction,
  posXY = tapListenerPosXY,
  group = tapListenerGroup,
  variable = tapListenerVariable,
  valueType = tapListenerValueType,
  boundaries = tapListenerShape,
  easing = tapListenerEasing,
  filters = tapListenerFilters,
  anchor = tapListenerAnchor,
  valuePopup = tapListenerValuePopup,
  pageEffect = tapListenerGotoEffect, -- gotoPage in page action
  pageName = tapListenerGotoName, -- gotoPage in page action
  referencePoint = tapListenerReferencePoint,
  attachToEdge = tapListenerCheckbox, -- simple responsive
  boolean = tapListenerBoolean,
  numFrames = tapListenerNumFrames
}

function M.buttonContextListener(name, actionbox)
  -- print("buttonContext", name)
  local actionEditor = require(kwikGlobal.ROOT.."editor.action.index")
  actionEditor:showActionTable(actionbox, name == "New")
end

return M
