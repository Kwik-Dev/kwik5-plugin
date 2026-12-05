local M = require(kwikGlobal.ROOT.."editor.parts.baseProps").new()
-- local PNG = require("png")
---------------------------
M.name = "classProps"

local Layer_Class = table:mySet {"variable"}
local PosXY_Class = table:mySet {"animation", "physics"}
local baseSetHandler = M.setHandler
M.onTapLayerSet = table:mySet {"_target", "over", "mask", "dropArea", "_filename", "sheetInfo", "to", "numFrame"}
M.onTapActionSet = table:mySet {"onComplete"}
M.onTapPosXYSet = table:mySet {"x", "y"}

function M:setHandler(UI, prop, obj)
  local currentClass = self.class
  if currentClass == nil and self.UI and self.UI.editor then
    currentClass = self.UI.editor.currentClass
  end
  if (currentClass == nil or tostring(currentClass) == "") and self.type then
    if tostring(self.type):find("physics") then
      currentClass = "physics"
    elseif tostring(self.type):find("animation") then
      currentClass = "animation"
    end
  end
  currentClass = tostring(currentClass or ""):lower()
  -- if prop and prop.name == "_target" then
  --   print("[TRACE][classProps.setHandler]", "prop", prop.name, "self.class", tostring(self.class), "currentClass", currentClass, "type", tostring(self.type), "hasLayerTap", tostring(self.onTapLayerSet[prop.name]))
  -- end
  if prop and self.onTapPosXYSet[prop.name] then
    if PosXY_Class[currentClass] then
      return baseSetHandler(self, UI, prop, obj)
    end
    obj.targetObject = self.targetObject
    obj:addEventListener("tap", function(event) self:tapListener(event, 'valuePopup') end)
    return nil, nil
  end
  return baseSetHandler(self, UI, prop, obj)
end
--
function M:setActiveProp(layer, class, suffix)
  -- print("activeProp", self.class, class, self.activeProp, layer)
  local name = self.activeProp
  local value = layer
  local UI = self.UI

  if class and class ~= "variable" and not self.onTapLayerSet[name] then
    value = layer .. "_" .. class
    if suffix then
      value = layer .. "_" .. class..suffix
    end
  end
  --
  if self.activeProp == "sheetInfo" then
    -- classProps is shared by every class editor (animation, action, audio,
    -- particles, ...), so self.objs may belong to a panel other than the one
    -- on screen. A missing field is not an error: the click does not apply,
    -- and it must not be reported as consumed (that would hide the layer
    -- table while filling nothing).
    local filenameObj = self:getObj("_filename")
    if not filenameObj or not filenameObj.field then
      return
    end
    local modPath, sheetType
    for i, obj in next, self.objs do
      if obj.field == nil then
        -- not a text field in this panel
      elseif obj.text == "sheetInfo" then
        local filename = layer:gsub(".png", ".lua")
        local path = system.pathForFile("App/" .. UI.book .. "/assets/" .. filename, system.ResourceDirectory)
        if path == nil then
          filename = layer:gsub(".png", ".json")
          path = system.pathForFile("App/" .. UI.book .. "/assets/" .. filename, system.ResourceDirectory)
          sheetType = "Animate"
        else
          modPath = "App/" .. UI.book .. "/assets/" .. filename
          -- print("@@@@@@@@@@@", modPath)
          modPath = modPath:gsub("/", ".")
          modPath = modPath:gsub(".lua", "")
          sheetType = "TexturePacker"
        end
        ---
        if path then
          obj.field.text = filename
        else
          obj.field.text = ""
          sheetType = "uniform-sized"
        end
      elseif not obj.text == "_target" then
        obj.field.text = ""
      end
    end
    --
    filenameObj.field.text = layer
    local sheetTypeObj = self:getObj("sheetType")
    if sheetTypeObj and sheetTypeObj.field then
      sheetTypeObj.field.text = sheetType
    end
    --
    if modPath then
      -- print("####", modPath)
      local sheetInfo = require(modPath)
      local numFramesObj = self:getObj("numFrames")
      if numFramesObj and numFramesObj.field then
        numFramesObj.field.text = #sheetInfo.frames
      end
    end
    --
    self:showThumnail(layer)
  elseif self.class == "video" and name == "url" then
    local obj = self:getObj(name)
    if not obj or not obj.field then
      return
    end
    obj.field.text = value
  else
    --
    -- check
    --
    -- animation.play, animation.pause, animation.resume
    local isValid = function(class)
      if Layer_Class[self.activeProp] then
        return self.activeProp == class
      elseif self.onTapLayerSet[self.activeProp] then
        return true
      end
    end

    --
    if isValid(class) then
      ---
      local obj = self:getObj(name)
      if not obj or not obj.field then
        -- see the note above: a click that fills nothing must not consume the
        -- event, otherwise the layer table hides and no panel opens
        return
      end
      obj.field.text = value
      if name == "_filename" and self.class == "sprite" then
        local w, h = self:showThumnail(layer)
        self:updateSheetInfo(w, h)
      -- local sheetOptions = {
      --   width = 50,
      --   height = 50,
      --   numFrames = 64,
      --   sheetContentWidth = 800,
      --   sheetContentHeight = 200
      -- }
      -- print("@@@@", UI.editor.currentClass)
        return true -- this makes the table hide
      end
      return true
    else
      -- TBI show popup
    end
  end
  --
end

function M:getObj(name)
  -- self.objs is nil until this panel has been created, and stale when another
  -- class editor (they all share this module) has rebuilt it since.
  if not self.objs then
    return nil
  end
  for i, v in next, self.objs do
    -- print("", name, v.text)
    if v.text == name then
      return v
    end
  end
end

function M:updateSheetInfo(sheetContentWidth, sheetContentHeight, modPath)
  -- print("@@@@@ updateSheetInfo", sheetContentWidth, sheetContentHeight)
  if sheetContentWidth then
    self:getObj("sheetContentWidth").field.text = sheetContentWidth
    self:getObj("sheetContentHeight").field.text = sheetContentHeight

    local numFrames = tonumber(self:getObj("numFrames").field.text) or 1
    local ratio = sheetContentWidth / sheetContentHeight

    if ratio > 0 then
      local width = sheetContentWidth / (numFrames / ratio)
      local height = sheetContentHeight / ratio
      self:getObj("_width").field.text = math.floor(width)
      self:getObj("_height").field.text = math.floor(height)
    else
      ratio = sheetContentWidth / sheetContentHeight
      local width = sheetContentWidth / ratio
      local height = sheetContentHeight / (numFrames / ratio)
      self:getObj("_width").field.text = math.floor(width)
      self:getObj("_height").field.text = math.floor(height)
    end
  end
end

function M:showThumnail(value, class)
  if self.showThumnailObj then
    self.showThumnailObj:removeSelf()
    self.showThumnailObj = nil
  end
  --
  local path = "App/" .. self.UI.book .. "/assets/" .. value
  if class then
    print("class:", class)
    path = "App/" .. self.UI.book .. "/assets/" ..class .."s/".. value
  end
  print("path", path)
  local obj = display.newImage(self.group, path)
  if obj then
    local w, h = obj.width, obj.height
    local scaleW = 200 / w
    local scaleH = 200 / h
    if scaleW > scaleH then
      obj:scale(scaleH, scaleH)
      obj.y = display.contentCenterY
    else
      obj:scale(scaleW, scaleW)
      obj.y = display.contentCenterY
    end
    obj.x = display.contentCenterX + 350
    self.showThumnailObj = obj

    -- local function printProg(line, totalLine)
    --   print(line .. " of " .. totalLine)
    -- end

    -- local function getPixelStr(pixel)
    --     return string.format("R: %d, G: %d, B: %d, A: %d", pixel.R, pixel.G, pixel.B, pixel.A)
    -- end

    -- local _path = system.pathForFile(path, system.ResourceDirectory)
    -- print("getPNGSize", width, height)
    -- local width, height = PNG.getPNGSize(_path)

    return w, h
  end
end
--
return M
