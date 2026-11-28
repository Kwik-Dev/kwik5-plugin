local name = ...
local parent, root = newModule(name)
local util = require(kwikGlobal.ROOT.."editor.util")
local scripts = require(kwikGlobal.ROOT.."editor.scripts.commands")
local json = require("json")

--[[
pasteMultiLayers
  Asset folder: App/"..book.."/assets/images/"..page
 properties.name.."."..properites.type or imagePath: "portrait/bg.png"
pasteMultiUniqueName
  Asset folder: App/"..book.."/assets/audios"
  audio.lua properties.filename properties;.folder
pasteClassToSelections
  animation
    layer_path.lua path.filename
    Asset folder: App/"..book.."/assets/images/"..page
  replacement
    layer_mask.lua properties.mask
      Asset folder: App/"..book.."/assets/images/"..page
    layer_particles.lua properites.filename textureFileName
      Asset folder: App/"..book.."/assets/particles"
    layer_sprite.lua properties.filename properties.sheefInfo
      Asset folder: App/"..book.."/assets/sprites"
    layer_sync.lua
      Asset folder: App/"..book.."/assets/audios"
      audioProps.filename = "sync/en/my_father_is_nice.mp3"
        textProps.filename = "my_father_is_nice.txt"
        textProps.sentenceDir = "sync/en/my_father_is_nice",
      =>
        sync/*/my_father_is_nice*
    layer_video_png.lua properties.url
      Asset folder: App/"..book.."/assets/videos"
    layer_video.lua properties.url
      Asset folder: App/"..book.."/assets/videos"
    layer_web.lua properties.url
      Asset folder: App/"..book.."/assets/www"
--]]

local readLua = util.readLua
local writeLua = util.writeLua

local archInfo = system.getInfo("architectureInfo")
local isWindows = archInfo == "x86" or archInfo == "x64" or
                 archInfo == "IA64" or archInfo == "ARM"

--
-- Build shell commands to copy asset file pairs. Returns the commands table.
-- Each entry in assetPairs is {src=..., dst=...[, isGlob=true]}.
-- When isGlob=true the src is treated as a directory and copied recursively.
--
local function copyAssetFiles(assetPairs)
  if not assetPairs or #assetPairs == 0 then return {} end
  local commands = {}
  for _, pair in ipairs(assetPairs) do
    local src = pair.src
    local dst = pair.dst
    if src and dst and src ~= dst then
      if isWindows then
        local srcW = src:gsub("/", "\\")
        local dstW = dst:gsub("/", "\\")
        local dstDir = pair.isGlob and dstW or (util.getPath(dstW) or "")
        if dstDir ~= "" then
          commands[#commands + 1] = "if not exist \"" .. dstDir .. "\" md \"" .. dstDir .. "\" 2>nul"
        end
        if pair.isGlob then
          commands[#commands + 1] = "xcopy /E /I /Y \"" .. srcW .. "\" \"" .. dstW .. "\""
        else
          commands[#commands + 1] = "copy \"" .. srcW .. "\" \"" .. dstW .. "\""
        end
      else
        local srcE = src:gsub(" ", "\\ ")
        local dstE = dst:gsub(" ", "\\ ")
        if pair.isGlob then
          commands[#commands + 1] = "mkdir -p " .. dstE .. ";cp -r " .. srcE .. "/ " .. dstE .. "/"
        else
          local dstDir = util.getPath(dst) or ""
          if dstDir ~= "" then
            dstDir = dstDir:gsub(" ", "\\ ")
          end
          commands[#commands + 1] = "mkdir -p " .. dstDir .. ";cp " .. srcE .. " " .. dstE
        end
      end
    end
  end
  return commands
end

--
-- Collect asset file pairs {src, dst} to copy when pasting a layer model.
-- srcBook/srcPage: source book and page names.
-- dstBook/dstPage: destination book and page names.
-- model: the layer/replacement/audio model from the clipboard.
-- class: the layer class string (e.g. "mask", "particles", "sprite", "sync", "video", "video_png", "web", "path"/"animation").
--
local function collectAssetPairs(srcBook, srcPage, dstBook, dstPage, model, class)
  local result = {}
  local function add(src, dst)
    if src and dst then
      result[#result + 1] = {src = src, dst = dst}
    end
  end

  local srcAssets = "App/" .. srcBook .. "/assets/"
  local dstAssets = "App/" .. dstBook .. "/assets/"

  if class == "audio" then
    -- layer_audio.lua: properties.folder / properties.filename -> audios/{folder}/{filename}
    local p = model.properties
    if p and p.filename then
      local srcBase = srcAssets .. "audios/"
      local dstBase = dstAssets .. "audios/"
      local folder = p.folder
      if folder and folder ~= "" then
        add(srcBase .. folder .. "/" .. p.filename,
            dstBase .. folder .. "/" .. p.filename)
      else
        add(srcBase .. p.filename,
            dstBase .. p.filename)
      end
    end

  elseif class == "mask" then
    -- layer_mask.lua: properties.mask -> images/{page}/{mask}.png
    local p = model.properties
    if p and p.mask and p.mask ~= "NIL" and p.mask ~= "nil" then
      add(srcAssets .. "images/" .. srcPage .. "/" .. p.mask .. ".png",
          dstAssets .. "images/" .. dstPage .. "/" .. p.mask .. ".png")
    end

  elseif class == "particles" then
    -- layer_particles.lua: properties.filename (json/lua) -> particles/{filename}
    -- textureFileName is embedded in the json/lua file, copy it as well
    local p = model.properties
    if p and p.filename then
      add(srcAssets .. "/" .. p.filename,
          dstAssets .. "/" .. p.filename)
      -- Resolve textureFileName from the particles definition file
      local textureFileName
      local ext = p.filename:match("%.([^%.]+)$")
      if ext == "json" then
        local filePath = system.pathForFile(srcAssets .. "/" .. p.filename,
                                            system.ResourceDirectory)
        if filePath then
          local f = io.open(filePath, "r")
          if f then
            local content = f:read("*a")
            f:close()
            local ok, decoded = pcall(json.decode, content)
            if ok and decoded and decoded.textureFileName then
              textureFileName = decoded.textureFileName
            end
          end
        end
      elseif ext == "lua" then
        -- Derive module path: "App/book/assets/particles/file.lua" -> module name
        local modPath = (srcAssets .. "/" .. p.filename):gsub("%.lua$", ""):gsub("/", ".")
        local ok, loaded = pcall(require, modPath)
        if ok and type(loaded) == "table" and loaded.textureFileName then
          textureFileName = loaded.textureFileName
        end
      end
      if textureFileName then
        add(srcAssets .. "particles/" .. textureFileName,
            dstAssets .. "particles/" .. textureFileName)
      end
    end

  elseif class == "sprite" then
    -- layer_sprite.lua: properties.filename (png) and properties.sheetInfo (lua/json)
    local p = model.properties
    if p then
      if p.filename then
        add(srcAssets .. "/" .. p.filename,
            dstAssets .. "/" .. p.filename)
        -- @2x and @4x variants: insert suffix before the extension
        local base = p.filename:match("^(.+)%.[^%.]+$")
        local ext  = p.filename:match("%.([^%.]+)$")
        if base and ext then
          for _, suffix in ipairs({"@2x", "@4x"}) do
            add(srcAssets .. "/" .. base .. suffix .. "." .. ext,
                dstAssets .. "/" .. base .. suffix .. "." .. ext)
          end
        end
      end
      if p.sheetInfo then
        add(srcAssets .. "/" .. p.sheetInfo,
            dstAssets .. "/" .. p.sheetInfo)
      end
    end

  elseif class == "sync" then
    -- layer_sync.lua: audioProps.filename (mp3) -> audios/{filename}
    --                 textProps.filename (txt) -> audios/{filename_as_txt}
    --                 textProps.sentenceDir (dir) -> audios/{sentenceDir}/*  (handled as glob, copy whole dir)
    if model.audioProps and model.audioProps.filename then
      add(srcAssets .. "audios/" .. model.audioProps.filename,
          dstAssets .. "audios/" .. model.audioProps.filename)
    end
    if model.textProps then
      if model.textProps.filename then
        add(srcAssets .. "audios/" .. model.textProps.filename,
            dstAssets .. "audios/" .. model.textProps.filename)
      end
      if model.textProps.sentenceDir then
        -- sentenceDir is a directory like "sync/en/my_father_is_nice"
        -- Pair with trailing / signals directory copy to the caller
        local sDir = model.textProps.sentenceDir
        result[#result + 1] = {
          src = srcAssets .. "audios/" .. sDir,
          dst = dstAssets .. "audios/" .. sDir,
          isDir = true
        }
      end
    end

  elseif class == "video" or class == "video_png" then
    -- layer_video.lua / layer_video_png.lua: properties.url -> videos/{url}
    local p = model.properties
    if p and p.url then
      add(srcAssets .. "/" .. p.url,
          dstAssets .. "/" .. p.url)
    end

  elseif class == "web" then
    -- layer_web.lua: properties.url -> www/{url}
    local p = model.properties
    if p and p.url then
      add(srcAssets .. "www/" .. p.url,
          dstAssets .. "www/" .. p.url)
    end

  elseif class == "path" or (model.path and model.path.filename) then
    -- animation path: path.filename -> images/{page}/{filename}
    if model.path and model.path.filename
        and model.path.filename ~= "nil" and model.path.filename ~= "NIL" then
      add(srcAssets .. "images/" .. srcPage .. "/" .. model.path.filename,
          dstAssets .. "images/" .. dstPage .. "/" .. model.path.filename)
    end

  else
    -- Default image layer (pasteMultiLayers / layer_image):
    -- imagePath is already "{page}/{name}.png" or properties.name + "." + properties.type
    local imagePath = model.imagePath
    local dstImagePath
    if not imagePath then
      local p = model.properties
      if p and p.name then
        local ext = (p.type and p.type ~= "NIL" and p.type) or "png"
        imagePath    = srcPage .. "/" .. p.name .. "." .. ext
        dstImagePath = dstPage .. "/" .. p.name .. "." .. ext
        -- @2x and @4x variants
        for _, suffix in ipairs({"@2x", "@4x"}) do
          add(srcAssets .. "images/" .. srcPage .. "/" .. p.name .. suffix .. "." .. ext,
              dstAssets .. "images/" .. dstPage .. "/" .. p.name .. suffix .. "." .. ext)
        end
      end
    else
      -- Replace srcPage prefix with dstPage for the destination
      dstImagePath = imagePath:gsub("^" .. srcPage .. "/", dstPage .. "/")
      -- @2x and @4x variants: insert suffix before the extension
      local basePath = imagePath:match("^(.+)%.[^%.]+$")
      local ext      = imagePath:match("%.([^%.]+)$")
      if basePath and ext then
        local dstBasePath = dstImagePath:match("^(.+)%.[^%.]+$")
        for _, suffix in ipairs({"@2x", "@4x"}) do
          add(srcAssets .. "images/" .. basePath    .. suffix .. "." .. ext,
              dstAssets .. "images/" .. dstBasePath .. suffix .. "." .. ext)
        end
      end
    end
    if imagePath then
      add(srcAssets .. "images/" .. imagePath,
          dstAssets .. "images/" .. dstImagePath)
    end
  end

  return result
end

--
-- Execute asset copies and return the accumulated shell commands.
-- Handles both regular file pairs and directory pairs (isDir=true).
--
local function executeAssetCopies(assetPairs)
  if not assetPairs or #assetPairs == 0 then return {} end
  local allCommands = {}
  local filePairs = {}
  local dirPairs  = {}
  for _, p in ipairs(assetPairs) do
    if p.isDir then
      dirPairs[#dirPairs + 1] = p
    else
      filePairs[#filePairs + 1] = p
    end
  end
  if #filePairs > 0 then
    local cmds = copyAssetFiles(filePairs)
    for _, c in ipairs(cmds) do allCommands[#allCommands + 1] = c end
  end
  for _, p in ipairs(dirPairs) do
    -- Use a wildcard copy for the directory
    local cmds = copyAssetFiles({{src = p.src, dst = p.dst, isGlob = true}})
    for _, c in ipairs(cmds) do allCommands[#allCommands + 1] = c end
  end
  return allCommands
end

local function resolveClipboardEntries(UI, data, class, indexModel)
  local mod, entries, indexEntries
  -- local isLayerClass = false

  if class == "audio" then
    mod = require(kwikGlobal.ROOT.."editor.audio.index")
    entries = data.components.audios
    indexEntries = indexModel.components.audios
    util:createNamesMapByLayer(indexEntries)
  elseif data.type == "group" then
    mod = require(kwikGlobal.ROOT.."editor.group.index")
    entries = data.components.groups
    indexEntries = indexModel.components.groups
    util:createNamesMapByLayer(indexEntries)
    -- if class and class:len() > 0 and class ~= "group" then
    --   isLayerClass = true
    -- end
  elseif class == "timer" then
    mod = require(kwikGlobal.ROOT.."editor.timer.index")
    entries = data.components.timers
    indexEntries = indexModel.components.timers
    util:createNamesMap(indexEntries)
  elseif class == "variable" then
    mod = require(kwikGlobal.ROOT.."editor.variable.index")
    entries = data.components.variables
    indexEntries = indexModel.components.variables
    util:createNamesMap(indexEntries)
  elseif class == "joint" then
    mod = require(kwikGlobal.ROOT.."editor.physics.index")
    entries = data.components.joints
    indexEntries = indexModel.components.joints
    util:createNamesMap(indexEntries)
  elseif class == "page" then
  elseif class and class:len() > 0 then
    mod = UI.editor:getClassModule(class) or {}
    entries = data.components.layers
    indexEntries = indexModel.components.layers
    -- isLayerClass = #entries == 1
    util:createNamesMapByLayer(indexEntries)
  else
    mod = {controller = require(kwikGlobal.ROOT.."editor.controller.index")}
    entries = data.components.layers
    indexEntries = indexModel.components.layers
    util:createNamesMapByLayer(indexEntries)
  end

  return mod, entries, indexEntries --, isLayerClass
end

local function processModelChange(updatedModel, model, class, dataType, classFolder)
  if dataType == "group" then
    local entry = {}
    entry[model.name] = {}
    table.insert(updatedModel.components.groups, entry)
    model.type = "group"
    classFolder = "group"
  elseif class == "timer" then
    table.insert(updatedModel.components.timers, model.name)
  elseif class == "variable" then
    table.insert(updatedModel.components.variables, model.name)
  elseif class == "joint" then
    table.insert(updatedModel.components.joints, model.name)
  elseif model.layerProps and model.layerProps.shapedWith then
    local props = model.layerProps
    local newLayer = {}
    newLayer[model.name] = {}
    classFolder = "shape"
    class = props.shapedWith
    for k, v in pairs(props) do
      if k == "color" then
        model.fill = {r=v[1], g= v[2], b=v[3], a=v[4]}
      elseif k == "radius" then
        model.path = {radius = v}
      elseif k ~= "name" then
        model[k] = v
      end
    end
    table.insert(updatedModel.components.layers, newLayer)
  elseif model.properties and model.properties.folder then
    -- printKeys(updatedModel.components.audios)
    if updatedModel.components.audios.short == nil then
      updatedModel.components.audios.short = {}
    end
    if updatedModel.components.audios.long == nil then
      updatedModel.components.audios.long = {}
    end
    if model.properties.folder == "short" then
      table.insert(updatedModel.components.audios.short, model.name)
    elseif model.properties.folder == "long" then
      table.insert(updatedModel.components.audios.long, model.name)
    end
  else
    -- print("@@@ no table insert @@")
    updatedModel = util.updateIndexModel(updatedModel, model.name, class, model.type)
  end

  return updatedModel, classFolder, class
end

-- local function renderAndSave(files, controller, book, page, layerName, classFolder, class, model)
--   if class == "timer" then
--     files[#files+1] = controller:render(book, page, nil, layerName, model)
--     files[#files+1] = controller:save(book, page, nil, layerName, model)
--   else
--     files[#files+1] = controller:render(book, page, layerName, classFolder, class, model)
--     files[#files+1] = controller:save(book, page, layerName, classFolder, model)
--   end
-- end

local function normalizeIndexKeys(node)
  if type(node) ~= "table" then
    return node
  end

  local normalized = {}
  for k, v in pairs(node) do
    local nk = k
    if type(k) == "string" then
      if k:match("^class%d+$") then
        nk = "class"
      elseif k:match("^layers%d+$") then
        nk = "layers"
      end
    end

    local nv = normalizeIndexKeys(v)
    if normalized[nk] ~= nil and type(normalized[nk]) == "table" and type(nv) == "table" then
      for i = 1, #nv do
        normalized[nk][#normalized[nk] + 1] = nv[i]
      end
    else
      normalized[nk] = nv
    end
  end
  return normalized
end

local function finalizeAndExecute(files, updatedModel, book, page, class, assetCommands)
  local renderedModel = util.createIndexModel(updatedModel)
  local normalizedModel = normalizeIndexKeys(renderedModel)
  files[#files + 1] = util.renderIndex(book, page, renderedModel)
  files[#files + 1] = util.saveIndex(book, page, nil, nil, normalizedModel)
  scripts.saveSelection(book, page, {{name = "pasted", class = class}})
  scripts.backupFiles(files)
  scripts.executeCopyFiles(files, nil, assetCommands)
end

--
-- Multi-class paste: clipboard layers each carry their own class field.
-- Only process layers whose names already exist in the destination page.
--
--[[
local function pasteMultiLayersClass(UI, data, indexModel, updatedModel, files, book, page, class,controller)
  local indexEntries = indexModel.components.layers
  util:createNamesMapByLayer(indexEntries)
  for i, model in next, data.components.layers do
    local entry = util.namesMap[model.name]
    local layerClass = model.class
    if entry and layerClass and layerClass:len() > 0 then
      local mod = UI.editor:getClassModule(layerClass) or {}
      local controller = mod.controller
      local layerClassFolder = UI.editor:getClassFolderName(layerClass)
      updatedModel = util.updateIndexModel(updatedModel, model.name, layerClass, model.type)
      local srcContents = readLua("App/"..data.book.."/components/"..data.page.."/layers/"..model.name.."_"..layerClass..".lua")
      local dstPath
      if UI.editor.currentType == "group" then
        dstPath = "App/"..book.."/components/"..page.."/groups/"..model.name.."_"..layerClass..".lua"
      else
        dstPath = "App/"..book.."/components/"..page.."/layers/"..model.name.."_"..layerClass..".lua"
      end
      writeLua(dstPath, srcContents)
      files[#files+1] = dstPath
      files[#files+1] = controller:save(book, page, model.name, layerClassFolder, model)
    end
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
end
--]]

--[[
local function pasteMultiGroupsClass(UI, data, indexModel, updatedModel, files, book, page, class,controller)
  local indexEntries = indexModel.components.groups
  util:createNamesMapByLayer(indexEntries)
  for i, model in next, data.components.groups do
    local entry = util.namesMap[model.name]
    local layerClass = model.class
    if entry and layerClass and layerClass:len() > 0 then
      local mod = UI.editor:getClassModule(layerClass) or {}
      local controller = mod.controller
      local layerClassFolder = UI.editor:getClassFolderName(layerClass)
      updatedModel = util.updateIndexModel(updatedModel, model.name, layerClass, model.type)
      local srcContents = readLua("App/"..data.book.."/components/"..data.page.."/groups/"..model.name.."_"..layerClass..".lua")
      local dstPath = "App/"..book.."/components/"..page.."/groups/"..model.name.."_"..layerClass..".lua"
      writeLua(dstPath, srcContents)
      files[#files+1] = dstPath
      files[#files+1] = controller:save(book, page, model.name, layerClassFolder, model)
    end
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
end
--]]

--
-- Multi-layer paste with no class: render each layer with layer_image template.
--
local function pasteMultiLayers(UI, data, indexModel, updatedModel, files, book, page, class, classFolder, controller)
  -- local indexEntries = indexModel.components.layers
  -- util:createNamesMapByLayer(indexEntries)
  local allAssetPairs = {}
  for i, model in next, data.components.layers do
    local original_name = model.name
    local entry = util.namesMap[model.name]
    if entry then
      model.name = util.uniqueName(model.name)
    end
    --
    local t = {}
    t[model.name] = {}
    table.insert(updatedModel.components.layers, t)
    --
    updatedModel = util.updateIndexModel(updatedModel, model.name, class, model.type)
    local srcContents = readLua("App/"..data.book.."/components/"..data.page.."/layers/"..original_name..".lua")
    local dstPath = "App/"..book.."/components/"..page.."/layers/"..model.name..".lua"
    writeLua(dstPath, srcContents)
    files[#files+1] = dstPath
    files[#files+1] = controller:save(book, page, model.name, classFolder, model)
    -- collect asset file pairs for this image layer
    local assetPairs = collectAssetPairs(data.book, data.page, book, page, model, nil)
    for _, p in ipairs(assetPairs) do allAssetPairs[#allAssetPairs+1] = p end
  end
  local assetCommands = executeAssetCopies(allAssetPairs)
  finalizeAndExecute(files, updatedModel, book, page, class, assetCommands)
end

local function pasteMultiGroups(UI, data, indexModel, updatedModel, files, book, page, class, classFolder, controller)
  -- local indexEntries = indexModel.components.groups
  -- util:createNamesMapByLayer(indexEntries)
  for i, model in next, data.components.groups do
    local original_name = model.name
    local entry = util.namesMap[model.name]
    if entry then
      model.name = util.uniqueName(model.name)
    end
        local t = {}
    t[model.name] = {}
    table.insert(updatedModel.components.groups, t)
    ---
    updatedModel = util.updateIndexModel(updatedModel, model.name, class, model.type)
    local srcContents = readLua("App/"..data.book.."/components/"..data.page.."/groups/"..original_name..".lua")
    local dstPath = "App/"..book.."/components/"..page.."/groups/"..model.name..".lua"
    writeLua(dstPath, srcContents)
    files[#files+1] = dstPath
    files[#files+1] = controller:save(book, page, model.name, classFolder, model)
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
end

--
-- Paste a page by copying it to a new destination name.
--
local function pastePage(data, book)
  local src = "App/" .. book .. "/index.lua"
  scripts.backupFiles(src)
  scripts.copyPage(book, data.page, data.page.."_copied") -- _dst == Solar2D
end

--
-- Copy a class model to selected layers or groups.
--
local function pasteClassToSelections(UI, data, entries, updatedModel, files, book, page, selections,controller)
  local allAssetPairs = {}
  for ii, vv in next, entries do
    local model = entries[ii]
    local original_name = model.name
    --original_name = model.target
    --
    local class = model.name:match("_(%a[%w_]*)$") or model.class or data.class or "layer"
    local contents = readLua("App/"..data.book.."/components/"..data.page.."/layers/"..model.name.."_"..class..".lua")
    local classFolder = UI.editor:getClassFolderName(class)
    print(model.name, class, classFolder)
    -- collect asset pairs for this class model (same assets apply regardless of target layer)
    local assetPairs = collectAssetPairs(data.book, data.page, book, page, model, class)
    for _, p in ipairs(assetPairs) do allAssetPairs[#allAssetPairs+1] = p end
    for i, v in next, selections do
      local layer = v.layer
      model.name = layer
      model.layer = layer
      if model.properties and model.properties.target then
        model.properties.target = layer
      end
      --
      -- print ("@@@", layer, class, UI.editor.currentType)
      -- print(json.prettify(model))

      updatedModel = util.updateIndexModel(updatedModel, layer, class, UI.editor.currentType) -- data.type for group
      -- save lua
      -- print(book, page, layer, classFolder, class)
      --printKeys(model)
      local newPath
      if UI.editor.currentType == "group" then
        newPath = "App/"..book.."/components/"..page.."/groups/"..model.name.."_"..class..".lua"
      else
        newPath = "App/"..book.."/components/"..page.."/layers/"..model.name.."_"..class..".lua"
      end
      -- save lua
      local layerContents = contents:gsub("%f[%a%d_]"..original_name.."%f[^%a%d_]", layer)
      writeLua(newPath, layerContents)
      files[#files+1] = newPath
      -- save json
      files[#files+1] = controller:save(book, page, layer, classFolder, model)
    end
  end
  local assetCommands = executeAssetCopies(allAssetPairs)
  finalizeAndExecute(files, updatedModel, book, page, class, assetCommands)
end

--
-- Paste entries that have a known class (audio, variable, timer, joint, layer, group).
--
--[[
local function pasteMulti(UI, data, class, indexModel, updatedModel, files, book, page, classFolder,controller)
  local controller = mod.controller
  ---
  -- print(json.prettify(indexEntries))
  --
  -- For multi-entry class paste, only apply entries that already match destination layer names.
  --
  for i, model in next, entries do
    local entry = util.namesMap[model.name]
    if  entry then
      updatedModel, classFolder, class = processModelChange(updatedModel, model, class, data.type, classFolder)
      if class == "timer" then
        local srcContents = readLua("App/"..data.book.."/components/"..data.page.."/timers/"..model.name..".lua")
        local dstPath = "App/"..book.."/components/"..page.."/timers/"..model.name..".lua"
        writeLua(dstPath, srcContents)
        files[#files+1] = dstPath
        files[#files+1] = controller:save(book, page, nil, model.name, model)
      else
        local srcContents = readLua("App/"..data.book.."/components/"..data.page.."/layers/"..model.name.."_"..class..".lua")
        local dstPath
        if classFolder == "group" then
          dstPath = "App/"..book.."/components/"..page.."/groups/"..model.name.."_"..class..".lua"
        else
          dstPath = "App/"..book.."/components/"..page.."/layers/"..model.name.."_"..class..".lua"
        end
        writeLua(dstPath, srcContents)
        files[#files+1] = dstPath
        files[#files+1] = controller:save(book, page, model.name, classFolder, model)
      end
    end
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
end
--]]

local function pasteMultiUniqueName(UI, data, class, indexModel, updatedModel, files, book, page, classFolder, controller, entries)
  ---
  -- print(json.prettify(indexEntries))
  --
  local allAssetPairs = {}
  for i, model in next, entries do
    local entry = util.namesMap[model.name]
    local original_name = model.name
    if entry then -- and (data.class == nil or data.class:len() ==0)
      -- print("####", model.name)
      model.name = util.uniqueName(model.name)
    end
    -- print("@@@@", model.name)
    updatedModel, classFolder, class = processModelChange(updatedModel, model, class, data.type, classFolder)

    -- collect asset pairs (audio, etc.)
    local assetPairs = collectAssetPairs(data.book, data.page, book, page, model, class)
    for _, p in ipairs(assetPairs) do allAssetPairs[#allAssetPairs+1] = p end

    -- if class == "timer" then
      local srcContents, dstPath
      --
      if model.properties.folder == "long" or model.properties.folder == "short" then
        srcContents = readLua("App/"..data.book.."/components/"..data.page.."/"..class .. "s/"..model.properties.folder.."/"..original_name..".lua")
        dstPath = "App/"..book.."/components/"..page.."/".. class.."s/"..model.properties.folder.."/"..model.name..".lua"
        writeLua(dstPath, srcContents)
        files[#files+1] = dstPath
        files[#files+1] = controller:save(book, page, model.properties.folder, model.name, model)
      else
        srcContents = readLua("App/"..data.book.."/components/"..data.page.."/"..class .. "s/"..original_name..".lua")
        dstPath = "App/"..book.."/components/"..page.."/".. class.."s/"..model.name..".lua"
        writeLua(dstPath, srcContents)
        files[#files+1] = dstPath
        files[#files+1] = controller:save(book, page, class, model.name, model)
      end
    -- else
    --   local srcContents = readLua("App/"..data.book.."/components/"..data.page.."/layers/"..original_name.."_"..class..".lua")
    --   local dstPath
    --   if classFolder == "group" then
    --     dstPath = "App/"..book.."/components/"..page.."/groups/"..model.name.."_"..class..".lua"
    --   else
    --     dstPath = "App/"..book.."/components/"..page.."/layers/"..model.name.."_"..class..".lua"
    --   end
    --   writeLua(dstPath, srcContents)
    --   files[#files+1] = dstPath
    --   files[#files+1] = controller:save(book, page, model.name, classFolder, model)
    -- end
  end
  local assetCommands = executeAssetCopies(allAssetPairs)
  finalizeAndExecute(files, updatedModel, book, page, class, assetCommands)
end

local instance = require("commands.kwik.baseCommand").new(
function(params)
  local UI = params.UI
  --  print(name)

  local layer = UI.editor.currentLayer
  local book, page = UI.book, UI.page
  local selections = UI.editor.selections or { layer }

  local data = UI.editor.clipboard:read()
  -- clipboard.actions = {}
  -- clipboard.actionCommands = {}
  -- --

  -- print(json.prettify(data))

  local files = {}
  local indexModel =  util.createIndexModel(UI.scene.model)
  local updatedModel = UI.scene.model
  -- UI.scene.model
  util.namesMap = {}


  local  layerDirs = util.getLayerDirs(book, page, layer)
  util.mkdir(unpack(layerDirs))
  -- when copy/paste is used in a different PC with a sample, these folders needs to be created
  util.mkdir("App", book, "components", page, "joints")
  util.mkdir("App", book, "components", page, "timers")
  util.mkdir("App", book, "components", page, "variables")
  util.mkdir("App", book, "components", page, "groups")
  util.mkdir("App", book, "components", page, "audios", "short")
  util.mkdir("App", book, "components", page, "audios", "long")
  util.mkdir("App", book, "components", page, "audios", "sync")

  local classFolder = UI.editor:getClassFolderName(data.class or "")
  local book, page, class = UI.book, UI.page, data.class
  local mod, entries, indexEntries = resolveClipboardEntries(UI, data, class, indexModel)
  local isGroup = (class and class:len() > 0 and class == "group" or data.type == "group")
  --
  --if params.selections then
  if data.class == nil then
    -- print("pastePage")
    pastePage(data, book)
  elseif data.class:len() > 0 and #data.components.layers > 0 then
    print("pasteClassToSelections")
    pasteClassToSelections(UI, data, entries, updatedModel, files, book, page, selections, mod.controller)
  elseif data.class == "" then
     if #data.components.layers > 0 then
      -- if  #data.components.layers > 1 and classFolder ==nil  then
        print("pasteMultiLayers")
        pasteMultiLayers(UI, data, indexModel, updatedModel, files, book, page, class, classFolder, mod.controller)
      -- elseif #data.components.layers == 1 then -- many classes to one layer
      --   print("pasteMultiLayersClass")
      --   pasteMultiLayersClass(UI, data, indexModel, updatedModel, files, book, page, class, mod.controller)
      -- end
    elseif #data.components.groups > 0  then
      -- if data.class == "" and #data.components.groups > 1 then
      print("pasteMultiGroups")
        pasteMultiGroups(UI, data, indexModel, updatedModel, files, book, page, class, classFolder, mod.controller)
      -- elseif #data.components.groups == 1 then
      --   pasteMultiGroupsClass(UI, data, indexModel, updatedModel, files, book, page, class, mod.controller)
      -- end
    end
  else
      --
      --  audio, variable etc
      --
      -- if #entries == 1 then
      print("pasteMultiUniqueName")
      pasteMultiUniqueName(UI, data, class, indexModel, updatedModel, files, book, page, classFolder, mod.controller, entries)
      -- else
      --   pasteMulti(UI, data, class, indexModel, updatedModel, files, book, page, classFolder, mod.controller)
      -- end
  end
end)
--
return instance
