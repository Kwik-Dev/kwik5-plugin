local name = ...
local parent,  root = newModule(name)

local Props = {
  name = "layerTable",
  eventName = "selectLayer",
  id = "layer"
}

local M = require(parent .."baseTable").new(Props)
local commands = require(parent.."layerTableCommands")
local util = require(kwikGlobal.ROOT.."editor.util")

local CLASS_ICON_SIZE = 16
local CLASS_ICON_GAP = 4

local function newIcon(option, iconName)
  if iconName == nil or iconName == "" then
    return nil
  end

  local obj = display.newImage(kwikGlobal.PATH.."../resources/images/icons/"..iconName.."Color_over.png")
  if obj == nil then
    obj = display.newImage(kwikGlobal.PATH.."../resources/images/icons/"..iconName..".png")
  end
  if obj == nil then
    return nil
  end

  obj.x = option.x
  obj.y = option.y
  local width = obj.width > 0 and obj.width or CLASS_ICON_SIZE
  local height = obj.height > 0 and obj.height or CLASS_ICON_SIZE
  obj.xScale = CLASS_ICON_SIZE / width
  obj.yScale = CLASS_ICON_SIZE / height
  return obj
end

local function parse(model)
  local name = nil
  local children = nil
  local class = nil
  for k, v in pairs(model) do
    name = k
    -- print(k, v)
    if type(v) == "table" then
        for _name, value in pairs(v) do
          -- print("", _name)
          if not (_name == "weight" or _name == "class" or _name == "events") then
            local layer = {}
            layer[_name] = value
            if children == nil then
              children = {}
            end
            -- children[#children + 1] = layer
            children[_name] = value
            --print("", _name, class, #children)
          end
          if _name == "class" then
            if type (value) == "table" then
              class = value
            else
              print("Warning", value, "is not in table {} ")
            end
          end
        end
    end
  end
  -- print(name, class, children)
  return name, class, children
end

local function normalizeClassToken(token)
  if token == nil then
    return nil
  end
  return string.lower((tostring(token):gsub("[%s_%-]", "")))
end

local function isClassMatch(classToken, selectedClass)
  local normalizedSelected = normalizeClassToken(selectedClass)
  local normalizedToken = normalizeClassToken(classToken)
  if normalizedSelected == nil or normalizedSelected == "" or normalizedToken == nil or normalizedToken == "" then
    return false
  end

  if normalizedToken == normalizedSelected then
    return true
  end

  if string.sub(normalizedToken, 1, #normalizedSelected) == normalizedSelected then
    return true
  end

  local className = util.getClassSuffix(tostring(classToken))
  return normalizeClassToken(className) == normalizedSelected
end

local function filterModelsByClass(models, selectedClass)
  if selectedClass == nil or selectedClass == "" then
    return models
  end

  local filtered = {}
  for i = 1, #models do
    local _, classes = parse(models[i])
    if classes then
      for j = 1, #classes do
        if isClassMatch(classes[j], selectedClass) then
          filtered[#filtered + 1] = models[i]
          break
        end
      end
    end
  end

  return filtered
end

--
-- this is used for physics.classProps, must be reset for other tools
--
function M:setClassProps(classProps)
  self.classProps = classProps
end

function M:getPosition(_xIndex, _yIndex)
  local xIndex = _xIndex or 0
  local yIndex = _yIndex or 0

  local marginX, marginY =22 + xIndex*5, 44 + yIndex
  -- self.x = self.rootGroup.selectLayer.x + marginX
  self.rectWidth = 100 + 10
  -- self.x = self.rectWidth/2 + marginX
  -- self.y = self.rootGroup.selectLayer.y + marginY
  return  self.rectWidth/2 + marginX, self.rootGroup.selectLayer.y + marginY
end

function M:removeClassHoverLabel(target)
  if target == nil then
    return
  end

  if target._classHoverTimer then
    timer.cancel(target._classHoverTimer)
    target._classHoverTimer = nil
  end

  local hoverLabel = target._classHoverLabel
  if hoverLabel and hoverLabel.removeSelf then
    hoverLabel:removeSelf()
  end
  target._classHoverLabel = nil
end

function M:showClassHoverLabel(target, event)
  local labelText = target and target.classLabel
  if labelText == nil or labelText == "" then
    return
  end

  local posX = (event and event.x or target.x) + 12
  local posY = (event and event.y or target.y) - 10

  if target._classHoverLabel == nil then
    local label = display.newText {
      text = labelText,
      x = posX,
      y = posY,
      font = native.systemFont,
      fontSize = 12,
      align = "left"
    }
    label.anchorX = 0
    label:setFillColor(0, 0.5, 1)
    self.group:insert(label)
    target._classHoverLabel = label
  else
    target._classHoverLabel.text = labelText
    target._classHoverLabel.x = posX
    target._classHoverLabel.y = posY
  end

  if target._classHoverTimer then
    timer.cancel(target._classHoverTimer)
  end
  target._classHoverTimer = timer.performWithDelay(
    350,
    function()
      self:removeClassHoverLabel(target)
    end
  )
end

function M:handleClassMouse(eventObj, event)
  local mouseEvent = event or eventObj
  local target = mouseEvent and mouseEvent.target or eventObj
  local eventType = mouseEvent and (mouseEvent.type or mouseEvent.phase) or nil

  if mouseEvent and (eventType == "move" or eventType == "hover" or eventType == "began") and not mouseEvent.isPrimaryButtonDown and not mouseEvent.isSecondaryButtonDown then
    self:showClassHoverLabel(target, mouseEvent)
  else
    self:removeClassHoverLabel(target)
  end

  return self.mouseHandler(mouseEvent)
end

function M:render(models, xIndex, yIndex, parentObj)
  local UI = self.UI
  local count = 0
  local objs = {}
  local option = self.option
  --
  local posX, posY = self:getPosition(xIndex, yIndex)
  --
  for i = 1, #models do
    local model = models[i]
    local entry = {}
    count = count + 1
    entry.name, entry.class, entry.children = parse(model)

    if xIndex > 0 then
      option.text = "├ " .. entry.name
      if i == #models then
        option.text = "└ " .. entry.name
      end
    else
      option.text = entry.name
    end
    option.x = posX
    option.y = posY + option.height * (count - 1 + yIndex)
    option.width = 100

    local obj = self.newText(option)
    obj.layer = entry.name
    obj.class = ""
    obj.parentObj = parentObj
    if UI.sceneGroup[entry.name] then
      obj.shapedWith = UI.sceneGroup[entry.name].shapedWith
    end

    obj.touch = function(eventObj, event)
      self:commandHandler(eventObj, event)
      return true
    end
    obj:addEventListener("touch", obj)
    obj:addEventListener("mouse", self.mouseHandler)

    local rect = display.newRect(obj.x - xIndex * 5, obj.y, self.rectWidth, option.height)
    rect:setFillColor(0.8 + xIndex * 0.05)
    rect.strokeWidth = 1
    self.group:insert(rect)
    self.group:insert(obj)

    obj.rect = rect
    objs[#objs + 1] = obj

    -- class
    if entry.class then
      obj.classEntries = {}
      local classStartX = posX + 14
      local classPitch = CLASS_ICON_SIZE + CLASS_ICON_GAP
      local classY = posY + option.height * (count - 1 + yIndex)

      for k = 1, #entry.class do
        local classToken = entry.class[k]
        local iconMeta = util.getClassIconMeta(classToken)
        option.text = classToken
        option.x = classStartX + (k - 1) * classPitch
        option.y = classY

        option.width = nil
        local classObj = nil
        local isIcon = false
        if iconMeta and iconMeta.icon then
          classObj = newIcon(option, iconMeta.icon)
          isIcon = classObj ~= nil
        end
        if classObj == nil then
          classObj = self.newText(option)
        else
          classObj.isHitTestable = true
        end

        classObj.parentObj = parentObj
        classObj.layer = entry.name

        local class, suffix = util.getClassSuffix(classToken)
        classObj.class = class
        classObj.suffix = suffix
        classObj.classLabel = iconMeta and iconMeta.label or class
        classObj.touch = function(eventObj, event)
          self:commandHandlerClass(eventObj, event)
          return true
        end
        classObj:addEventListener("touch", classObj)
        classObj.mouse = function(eventObj, event)
          self:handleClassMouse(eventObj, event)
          return true
        end
        classObj:addEventListener("mouse", classObj)

        local rectWidth = isIcon and (CLASS_ICON_SIZE + 8) or (classObj.width + 10)
        local rect = display.newRect(classObj.x, classObj.y, rectWidth, option.height)
        rect:setFillColor(0.8)
        self.group:insert(rect)
        self.group:insert(classObj)

        classObj.rect = rect
        objs[#objs + 1] = classObj
        obj.classEntries[k] = classObj
      end
    end

    -- children
    if entry.children and #entry.children > 0 then
      local childEntries, c = self:render(entry.children, xIndex + 1, count + yIndex, obj)
      count = count + c
      obj.text = obj.layer

      for k, v in pairs(childEntries) do
        objs[#objs + 1] = v
      end
      obj.childEntries = childEntries
      obj.isIndex = true
    end
  end

  self.rootGroup:insert(self.group)
  self.rootGroup.layerTable = self.group
  return objs, count
end

--
function M:create(UI)
  self.commandHandlerClass = commands.commandHandlerClass
  self.commandHandler = commands.commandHandler
  self.mouseHandler = commands.mouseHandler

  -- if self.rootGroup then return end

  self:initScene(UI)
  self.selections = {}

  self.UI = UI

  function self:renderLayerStore(storePayload)
    local payload = storePayload or {value = {}}
    local sourceModels = payload.value or {}

    self:destroy()
    self.selection = nil
    self.selections = {}

    if #sourceModels == 0 then
      self.classProps = nil
    end

    self.objs = self:render(sourceModels, 0, 0)
    self:show() -- this needs from asset > activeProp
    if payload.isActiveProp then
      if self.group.homeX == nil or self.group.homeY == nil then
        self.group.homeX = self.group.x
        self.group.homeY = self.group.y
      end
      self.group.oriX = self.group.x
      self.group.oriY = self.group.y
      local viewStore = UI.editor and UI.editor.viewStore or nil
      local commandbox = viewStore and viewStore.commandbox or nil
      local propsTable = viewStore and viewStore.actionCommandPropsTable or nil

      local bounds = self.group.contentBounds
      local localLeft, localTop = 22, 44
      local groupWidth = 220
      if bounds then
        localLeft = bounds.xMin - self.group.x
        localTop = bounds.yMin - self.group.y
        groupWidth = bounds.xMax - bounds.xMin
      end

      local desiredLeft = display.contentCenterX + 160
      local desiredTop = display.contentCenterY - 100
      local useClassPropsAnchor = self.classProps and self.classProps.class == "video" and self.classProps.activeProp == "_target"

      if commandbox and not useClassPropsAnchor then
        desiredLeft = commandbox.left or desiredLeft

        local commandBottom = nil
        if commandbox.scrollView and commandbox.scrollView.contentBounds then
          commandBottom = commandbox.scrollView.contentBounds.yMax
        elseif commandbox.scrollView and commandbox.scrollView.y and commandbox.scrollView.height then
          commandBottom = commandbox.scrollView.y + commandbox.scrollView.height * 0.5
        elseif commandbox.selectedText and commandbox.selectedText.y then
          commandBottom = commandbox.selectedText.y + 20
        end

        if commandBottom then
          desiredTop = commandBottom + 12
        end
      end

      if (useClassPropsAnchor or (not commandbox and not propsTable)) and self.classProps then
        local classBounds = self.classProps.group and self.classProps.group.contentBounds or nil
        local leftGap = 12

        local classLeft, classTop = nil, nil
        if self.classProps.objs then
          for i, obj in next, self.classProps.objs do
            local objBounds = obj.contentBounds
            if not objBounds and obj.rect then
              objBounds = obj.rect.contentBounds
            end

            if objBounds then
              classLeft = classLeft and math.min(classLeft, objBounds.xMin) or objBounds.xMin
              classTop = classTop and math.min(classTop, objBounds.yMin) or objBounds.yMin
            elseif obj.x and obj.y then
              classLeft = classLeft and math.min(classLeft, obj.x) or obj.x
              classTop = classTop and math.min(classTop, obj.y) or obj.y
            end
          end
        end

        if classLeft and classTop then
          desiredLeft = classLeft - groupWidth - leftGap
          desiredTop = classTop
        elseif classBounds then
          desiredLeft = classBounds.xMin - groupWidth - leftGap
          desiredTop = classBounds.yMin
        end

        local activeName = self.classProps.activeProp or "_target"
        local activeObj = nil
        if self.classProps.getObj then
          activeObj = self.classProps:getObj(activeName)
          if not activeObj and activeName ~= "_target" then
            activeObj = self.classProps:getObj("_target")
          end
        end

        if activeObj then
          local activeBounds = activeObj.contentBounds
          if not activeBounds and activeObj.rect then
            activeBounds = activeObj.rect.contentBounds
          end

          if activeBounds then
            if not classBounds and not classLeft then
              desiredLeft = activeBounds.xMax + 14
              desiredTop = activeBounds.yMin
            end
          elseif activeObj.x and activeObj.y then
            if not classBounds and not classLeft then
              desiredLeft = activeObj.x + 14
            end
            desiredTop = activeObj.y - 10
          end
        end
      end

      if propsTable and propsTable.x and not useClassPropsAnchor then
        local rightMargin = 16
        local maxLeft = propsTable.x - groupWidth - rightMargin
        if desiredLeft > maxLeft then
          desiredLeft = maxLeft
        end
      end

      local safeOriginX = display.safeScreenOriginX or display.screenOriginX or 0
      local safeOriginY = display.safeScreenOriginY or display.screenOriginY or 0
      local safeWidth = display.safeActualContentWidth or display.actualContentWidth or display.contentWidth or 320
      local safeHeight = display.safeActualContentHeight or display.actualContentHeight or display.contentHeight or 480
      local groupHeight = 220
      if bounds then
        groupHeight = bounds.yMax - bounds.yMin
      end
      local minLeft = safeOriginX + 8
      local maxLeft = safeOriginX + safeWidth - groupWidth - 8
      local minTop = safeOriginY + 8
      local maxTop = safeOriginY + safeHeight - groupHeight - 8
      if maxLeft < minLeft then maxLeft = minLeft end
      if maxTop < minTop then maxTop = minTop end
      desiredLeft = math.max(minLeft, math.min(maxLeft, desiredLeft))
      desiredTop = math.max(minTop, math.min(maxTop, desiredTop))

      self.group.x = desiredLeft - localLeft
      self.group.y = desiredTop - localTop
      self.group:toFront()
      print("layerTable position", self.group.x, self.group.y)
    end
  end

  function self:renderLayerStoreWithFilter(storePayload)
    local payload = storePayload or {value = {}}
    local sourceModels = payload.value or {}

    if payload.isActiveProp or not UI.editor.layerClassFilterStore then
      self:renderLayerStore(payload)
      return
    end

    local filteredModels = filterModelsByClass(sourceModels, UI.editor.layerClassFilterStore.value)
    self:renderLayerStore{
      isActiveProp = payload.isActiveProp,
      value = filteredModels
    }
  end
  UI.editor.layerStore:listen(
    function(foo, fooValue)
      self.lastLayerStorePayload = {
        isActiveProp = fooValue and fooValue.isActiveProp,
        value = fooValue and fooValue.value or {}
      }
      self:renderLayerStore(fooValue)
    end
  )

  if UI.editor.layerClassFilterStore then
    UI.editor.layerClassFilterStore:listen(
      function()
        if self.lastLayerStorePayload and not self.lastLayerStorePayload.isActiveProp then
          self:renderLayerStoreWithFilter(self.lastLayerStorePayload)
        end
      end
    )
  end
end

local function findClassObj(obj, class)
  if obj.classEntries then
    --look for class
    for j=1, #obj.classEntries do
      local classObj = obj.classEntries[j]
      if classObj.class == class then
        -- create or create class
        classObj.index = j
        return classObj
      end
    end
  end
  return nil
end

--
-- args = {"book", "page", "groupOne", "groupTwo", "chidLayer"}
--  so findObj(layerTable.objs, args, 3) to start the function
--
local function findObj(objs, args, nLevel)
  local layer = args[nLevel]
  local argsLength = #args
  for i=1, #objs do
    local obj = objs[i]
    -- print(i, obj.layer, layer, nLevel, argsLength)
    if argsLength == nLevel then
      if obj.layer == layer then
        -- print("matched", i, obj.layer)
        return obj
      end
    elseif obj.layer == layer then
      obj = findObj(obj.childEntries, args, nLevel+1)
      if obj then
        return obj
      end
    end
  end
  return nil
end

M.findClassObj = findClassObj
M.findObj = findObj
--
--
return M
