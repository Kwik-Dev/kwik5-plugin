local name = ...
local parent,root, M = newModule(name)

local propsTable = require(root .. "parts.propsTable")
local selectors = require(root.."parts.selectors")

local layerTableCommands = require(kwikGlobal.ROOT.."editor.parts.layerTableCommands")
local contextButtons = require(kwikGlobal.ROOT.."editor.parts.buttons")
local handlerMap  = require(kwikGlobal.ROOT.."editor.asset.model")
local json = require("json")

local posX = display.contentCenterX*0.75

function M.mouseHandler(event)
  if event.isSecondaryButtonDown and event.target.isSelected then
    -- print("@@@@selected")
    contextButtons.openEditorObj.text = "open folder"
    contextButtons:showContextMenu(posX, event.y,  {class="asset", folder=M.class.."s", selections=M.selections})
  else
    -- print("@@@@not selected")
  end
  return true
end

-- target.class will be audio.long or audio.short or audio.sync
-- a sync audio can be multiple

local lastTool, lastClass
---
function M:iconsHandler(event, class, tool)
  if self.group.isVisible == false then
    self:show()
    selectors.assetsSelector:show()
  else

    self:hide()
    -- selectors.assetsSelector:hide()
    -- selectors.componentSelector:show()
    -- selectors.componentSelector:onClick(true,  "layerTable")

    -- should we use BT with "add component"?
    -- for k, v in pairs(event.target.muiOptions) do print(k, v) end
    local name = event.target.muiOptions.name
    --
    -- printTable(self.selection)
    --
    if self.selection then
      if lastTool then
        -- print("#########", lastTool)
        self.UI.scene.app:dispatchEvent {
          name = "editor.selector."..lastTool,
          UI = self.UI,
          class = lastClass,
          hide = true
        }
      end
      lastTool = tool
      lastClass = class
      --
      self.UI.scene.app:dispatchEvent {
        name = "editor.selector."..tool,
        UI = self.UI,
        class = class,
        asset = self.selection.asset,
        isUpdatingAsset = true,
        isNew = (name ~= "trash-icon"),
        isDelete = (name == "trash-icon")
      }
      --
      if  #self.selections > 0 then
        for i = 1, #self.selections do
          if self.selections[i].rect then
            self.selections[i].rect:setFillColor(0.8)
          end
        end
      end
    else
      native.showAlert( "alert", "Please select a file")
    end
  end
end


local function getHandler(assetName)
  -- print(assetName)
  local ret =  handlerMap[assetName]
  if ret then
    return ret.modify
  else
    return {}
  end
end

local function getClass(assetName)
  return handlerMap[assetName].class
end

local function getClassModule(class)
  if class == "particles" then
    return handlerMap[class].tool
  else
    return handlerMap[class.."s"].tool
  end
end

function M:touchHandler(target, event)
  if event.phase == "began" or event.phase == "moved" then  return end
  layerTableCommands.clearSelections(self, "asset")
  -- print(self.controlDown)
  if self:isAltDown() then
    if layerTableCommands.showLayerProps(self, target) then
      print("---- none for assets ------?")
    end
  elseif self:isControlDown() then -- mutli selections
    print("multi", #self.selections)
    layerTableCommands.multiSelections(self, target)
  elseif self.classProps then
    print("target.text", target.text)
    -- Construct full path for video/audio assets
    local value = target.text
    if target.asset and target.asset.path and target.asset.path ~= "" then
      value = target.asset.path .. "/" .. target.asset.name
    end
    self.classProps:setActiveProp(value)
  else
    if layerTableCommands.singleSelection(self, target) then
      -- TBI
      -- dispatchEvent to the class editor
      if target.class then
        -- print(target.class)
        -- printKeys(self.selection.asset)
        self.UI.scene.app:dispatchEvent {
          name = "editor.selector."..getClassModule(target.class),
          UI = self.UI,
          class = target.class,
          asset = self.selection.asset,
          isUpdatingAsset = false,
          isNew = (name ~= "trash-icon"),
          isDelete = (name == "trash-icon")
        }
      end
      -- Create preview for particles and video when not in update/create mode
      local class = target.class
      if class == "particles" then
        self:createParticlesPreview(target.asset)
      elseif class == "video" then
        self:createVideoPreview(target.asset)
      end
    end
  end
  return true
end
--
function M:removePreview()
  if self.previewObj then
    pcall(function() self.previewObj:removeSelf() end)
    self.previewObj = nil
    print("[PREVIEW] preview removed")
  end
end

function M:createParticlesPreview(asset)
  self:removePreview()
  local UI = self.UI
  if not UI then return end
  local currentLayerName = UI.editor and UI.editor.currentLayer
  if not currentLayerName then
    print("[PREVIEW] no currentLayer for particles preview")
    return
  end
  local sceneGroup = UI.sceneGroup
  local target = sceneGroup and sceneGroup[currentLayerName]
  if not target then
    print("[PREVIEW] target layer not found:", currentLayerName)
    return
  end
  local assetName = asset.name
  local assetPath = asset.path or ""
  local filename
  if assetPath == "" or assetPath == "particles" then
    filename = "particles/" .. assetName
  else
    filename = assetPath .. "/" .. assetName
  end
  local emitterParams
  if filename:find("%.json") then
    local filePath = system.pathForFile("App/" .. UI.book .. "/assets/" .. filename, UI.props.systemDir)
    local f = filePath and io.open(filePath, "r")
    if not f then
      print("[PREVIEW] cannot open json:", filename)
      return
    end
    local fileData = f:read("*a")
    f:close()
    emitterParams = json.decode(fileData)
  elseif filename:find("%.lua") then
    local mod = "App." .. UI.book .. ".assets." .. filename:gsub("%.lua$", "")
    mod = mod:gsub("/", ".")
    -- force reload in case params changed
    package.loaded[mod] = nil
    local ok, result = pcall(require, mod)
    if not ok then
      print("[PREVIEW] cannot load lua:", mod, result)
      return
    end
    emitterParams = result
  end
  if not emitterParams then
    print("[PREVIEW] no emitterParams for:", filename)
    return
  end
  local params = {}
  for k, v in pairs(emitterParams) do params[k] = v end
  if UI.props and UI.props.particleDir and params.textureFileName then
    params.textureFileName = UI.props.particleDir .. params.textureFileName
  end
  local ok, obj = pcall(display.newEmitter, params, UI.props and UI.props.systemDir)
  if ok and obj then
    obj.x = target.x
    obj.y = target.y
    sceneGroup:insert(obj)
    self.previewObj = obj
    print("[PREVIEW] particles preview created at", obj.x, obj.y, "layer", currentLayerName)
  else
    print("[PREVIEW] failed to create emitter:", obj)
  end
end

function M:createVideoPreview(asset)
  self:removePreview()
  local UI = self.UI
  if not UI then return end
  if UI.props and UI.props.turnOffNativeVideo then return end
  local currentLayerName = UI.editor and UI.editor.currentLayer
  local sceneGroup = UI.sceneGroup

  local gx, gy, w, h
  local target

  -- If currentLayer is nil or empty, show video at top center
  if not currentLayerName or currentLayerName == "" then
    print("[PREVIEW] no currentLayer, showing video at top center")
    gx = display.contentCenterX
    gy = 50  -- Top center (50 pixels from top)
    w = 200  -- Fixed width
    h = 150  -- Fixed height
  else
    target = sceneGroup and sceneGroup[currentLayerName]
    if not target then
      print("[PREVIEW] target layer not found:", currentLayerName)
      return
    end

    if type(target.localToContent) == "function" then
      gx, gy = target:localToContent(0, 0)
    elseif target.parent and type(target.parent.localToContent) == "function" then
      gx, gy = target.parent:localToContent(target.x or 0, target.y or 0)
    else
      gx = target.x or display.contentCenterX
      gy = target.y or display.contentCenterY
      print("[PREVIEW] localToContent is unavailable for:", currentLayerName)
    end

    w = (target.width or 100) / 4
    h = (target.height or 80) / 4
  end

  local ok, obj = pcall(native.newVideo, gx, gy, w, h)
  if not ok or not obj then
    print("[PREVIEW] failed to create native.newVideo:", obj)
    return
  end

  -- Debug logging for path construction
  print("[PREVIEW][DEBUG] asset.name:", asset.name)
  print("[PREVIEW][DEBUG] asset.path:", asset.path)
  print("[PREVIEW][DEBUG] UI.book:", UI.book)
  print("[PREVIEW][DEBUG] UI.props.videoDir:", UI.props and UI.props.videoDir or "nil")

  local assetPath = asset.path or ""
  local relativePath = (assetPath ~= "") and (assetPath .. "/" .. asset.name) or asset.name
  local videoDir = UI.props and UI.props.videoDir or ""
  if videoDir ~= "" and videoDir:sub(-1) ~= "/" then
    videoDir = videoDir .. "/"
  end
  -- Strip videoDir from relativePath if present
  if videoDir ~= "" and relativePath:sub(1, #videoDir) == videoDir then
    relativePath = relativePath:sub(#videoDir + 1)
  end
  relativePath = relativePath:gsub("^/+", "")

  print("[PREVIEW][DEBUG] after stripping videoDir, relativePath:", relativePath)

  local isLocal = not relativePath:find("^https?://")
  if isLocal and UI.props and UI.props.videoDir then
    -- The canonical path is relativePath (asset.path + "/" + asset.name)
    -- For obj:load(), we need a path relative to UI.props.systemDir
    -- The path should include "App/<book>/assets/" prefix since that's where files are stored
    -- Note: asset.path is relative to assets folder, so we need to prepend the video folder
    local loadPath = "App/" .. UI.book .. "/assets/" .. relativePath
    -- If asset.path doesn't start with "videos/", prepend it (since videoDir is "videos/")
    -- Also handle the case where asset.path is empty (file is directly in videos folder)
    if assetPath ~= "" and not assetPath:find("^videos/") or assetPath == "" then
      -- Extract the video folder name from videoDir (e.g., "videos" from "App/replacement/assets/videos/")
      local videoFolder = videoDir:gsub("App/" .. UI.book .. "/assets/", "")
      videoFolder = videoFolder:gsub("/$", "")
      loadPath = "App/" .. UI.book .. "/assets/" .. videoFolder .. "/" .. relativePath
    end
    local expected = loadPath
    print("[PREVIEW][DEBUG] loadPath:", loadPath)
    print("[PREVIEW][DEBUG] expected path:", expected)
    local resolved = system.pathForFile(expected, UI.props.systemDir)
    print("[PREVIEW][DEBUG] resolved path:", resolved or "nil")
    if not resolved then
      print("[PREVIEW] video file not found for preview:", expected)
      pcall(function() obj:removeSelf() end)
      return
    end
    -- Use relative path with system.ResourceDirectory as base for obj:load()
    -- This is the correct way to load files from the resource directory
    local loadOk = pcall(function()
      obj:load(loadPath, system.ResourceDirectory)
      obj:play()
    end)
    if not loadOk then
      print("[PREVIEW] video load error:", loadPath)
    end
  elseif not isLocal then
    pcall(function()
      obj:load(relativePath, media.RemoteSource)
      obj:play()
    end)
  end
  self.previewObj = obj
  print("[PREVIEW] video preview created at", gx, gy, "layer", currentLayerName)
end

--
function M:storeListener(foo, fooValue, render)
  -- print("-------------------- storeListener ---------", fooValue.class)
  -- print(debug.traceback())
  --print(json.prettify(fooValue))
  --print("assetStore", #fooValue)
  --
  self:destroy()
  self.selection = nil
  self.selections = {}
  self.objs = {}
  self.commandHandler = getHandler(fooValue.value.class)
  if fooValue.value == nil then
    --render({}, 0, 0)
  else

     if self.lastClass and self.classProps==nil then
      local tool = self.UI.editor:getClassModule(self.lastClass)
       if tool then
          -- print("### lastTool", tool.id)
          tool.controller:hide()
       end
     end

    local asset = handlerMap[fooValue.value.class]
    if asset then
       self.class = asset.class
       self.lastClass= asset.class
      --
      -- local anchor = self.rootGroup[self.eventName].rect
      render(fooValue.value.decoded or {}, asset.class )
      if asset then
        self:createIcons(asset.icons, asset.class, asset.tool)
      end
    else
      -- fooValue.value.class is missing.
      -- assets/model.lua
      --   audios = {class = "audio",
      --   videos = {class = "video",
      --   sprites = {class = "sprite"
      --   syncs = {class = "sync",
    end
  end
  self:show()
end
--
return M
