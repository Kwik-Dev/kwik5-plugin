local name = ...
local parent, root = newModule(name)
local util = require(kwikGlobal.ROOT.."editor.util")
local scripts = require(kwikGlobal.ROOT.."editor.scripts.commands")
local json = require("json")

--[[
layer_path.lua path.filename
audio.lua properties.filename properties;.folder
layer_mask.lua properties.mask
layer_particles.lua properites.filename textureFileName
layer_sprite.lua properties.filename properties.sheefInfo
layer_sync.lua
  audioProps.filename = "sync/en/my_father_is_nice.mp3"
    textProps.filename = "my_father_is_nice.txt"
    textProps.sentenceDir = "sync/en/my_father_is_nice",
  =>
     sync/*/my_father_is_nice*
layer_video_png.lua properties.url
layer_video.lua properties.url
layer_web.lua properties.url
--]]

local readLua = util.readLua
local writeLua = util.writeLua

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

local function finalizeAndExecute(files, updatedModel, book, page, class)
  local renderedModel = util.createIndexModel(updatedModel)
  local normalizedModel = normalizeIndexKeys(renderedModel)
  files[#files + 1] = util.renderIndex(book, page, renderedModel)
  files[#files + 1] = util.saveIndex(book, page, nil, nil, normalizedModel)
  scripts.saveSelection(book, page, {{name = "pasted", class = class}})
  scripts.backupFiles(files)
  scripts.executeCopyFiles(files)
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
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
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
  for ii, vv in next, entries do
    local model = entries[ii]
    local contents = readLua("App/"..data.book.."/components/"..data.page.."/layers/"..model.name..".lua")
    local class = model.name:split("_")[2] or "layer"
    local classFolder = UI.editor:getClassFolderName(class)
    print(model.name, class, classFolder)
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
      writeLua(newPath, contents)
      files[#files+1] = newPath
      -- save json
      files[#files+1] = controller:save(book, page, layer, classFolder, model)
    end
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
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
  for i, model in next, entries do
    local entry = util.namesMap[model.name]
    local original_name = model.name
    if entry then -- and (data.class == nil or data.class:len() ==0)
      -- print("####", model.name)
      model.name = util.uniqueName(model.name)
    end
    -- print("@@@@", model.name)
    updatedModel, classFolder, class = processModelChange(updatedModel, model, class, data.type, classFolder)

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
  finalizeAndExecute(files, updatedModel, book, page, class)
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
    -- print("pasteClassToSelections")
    pasteClassToSelections(UI, data, entries, updatedModel, files, book, page, selections, mod.controller)
  elseif data.class == "" then
     if #data.components.layers > 0 then
      -- if  #data.components.layers > 1 and classFolder ==nil  then
        -- print("pasteMultiLayers")
        pasteMultiLayers(UI, data, indexModel, updatedModel, files, book, page, class, classFolder, mod.controller)
      -- elseif #data.components.layers == 1 then -- many classes to one layer
      --   print("pasteMultiLayersClass")
      --   pasteMultiLayersClass(UI, data, indexModel, updatedModel, files, book, page, class, mod.controller)
      -- end
    elseif #data.components.groups > 0  then
      -- if data.class == "" and #data.components.groups > 1 then
      -- print("pasteMultiGroups")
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
      pasteMultiUniqueName(UI, data, class, indexModel, updatedModel, files, book, page, classFolder, mod.controller, entries)
      -- else
      --   pasteMulti(UI, data, class, indexModel, updatedModel, files, book, page, classFolder, mod.controller)
      -- end
  end
end)
--
return instance
