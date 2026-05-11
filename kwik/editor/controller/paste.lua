local name = ...
local parent, root = newModule(name)
local util = require(kwikGlobal.ROOT.."editor.util")
local scripts = require(kwikGlobal.ROOT.."editor.scripts.commands")
local json = require("json")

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
  else
    updatedModel = util.updateIndexModel(updatedModel, model.name, class, model.type)
  end

  return updatedModel, classFolder, class
end

local function renderAndSave(files, controller, book, page, layerName, classFolder, class, model)
  if class == "timer" then
    files[#files+1] = controller:render(book, page, nil, layerName, model)
    files[#files+1] = controller:save(book, page, nil, layerName, model)
  else
    files[#files+1] = controller:render(book, page, layerName, classFolder, class, model)
    files[#files+1] = controller:save(book, page, layerName, classFolder, model)
  end
end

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
local function pasteMultiLayersClass(UI, data, indexModel, updatedModel, files, book, page, class)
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
      files[#files+1] = controller:render(book, page, model.name, layerClassFolder, layerClass, model)
      files[#files+1] = controller:save(book, page, model.name, layerClassFolder, model)
    end
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
end

local function pasteMultiGroupsClass(UI, data, indexModel, updatedModel, files, book, page, class)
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
      files[#files+1] = controller:render(book, page, model.name, layerClassFolder, layerClass, model)
      files[#files+1] = controller:save(book, page, model.name, layerClassFolder, model)
    end
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
end

--
-- Multi-layer paste with no class: render each layer with layer_image template.
--
local function pasteMultiLayers(data, indexModel, updatedModel, files, book, page, class, classFolder)
  local controller = require(kwikGlobal.ROOT.."editor.controller.index")
  local indexEntries = indexModel.components.layers
  util:createNamesMapByLayer(indexEntries)
  for i, model in next, data.components.layers do
    local entry = util.namesMap[model.name]
    if not entry then
      model.name = util.uniqueName(model.name)
    end
    updatedModel = util.updateIndexModel(updatedModel, model.name, class, model.type)
    files[#files+1] = controller:render(book, page, model.name, classFolder, class, model)
    files[#files+1] = controller:save(book, page, model.name, classFolder, model)
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
end

local function pasteMultiGroups(data, indexModel, updatedModel, files, book, page, class, classFolder)
  local controller = require(kwikGlobal.ROOT.."editor.controller.index")
  local indexEntries = indexModel.components.groups
  util:createNamesMapByLayer(indexEntries)
  for i, model in next, data.components.groups do
    local entry = util.namesMap[model.name]
    if not entry then
      model.name = util.uniqueName(model.name)
    end
    updatedModel = util.updateIndexModel(updatedModel, model.name, class, model.type)
    files[#files+1] = controller:render(book, page, model.name, classFolder, class, model)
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
local function pasteClassToSelections(data, entries, controller, updatedModel, files, book, page, class, classFolder, selections)
  local model = entries[1]
  for i, v in next, selections do
    local layer = v.layer
    model.name = layer
    model.layer = layer
    if model.properties and model.properties.target then
      model.properties.target = layer
    end
    if data.type == "group" then
      -- classFolder = "group"
      model.type  = "group" -- is a linear/button copied from a normal layer instead of a group?
    end
    -- print ("@@@", layer, class, data,type)
    -- print(json.prettify(model))

    updatedModel = util.updateIndexModel(updatedModel, layer, class, data.type) -- data.type for group
    -- save lua
    files[#files+1] = controller:render(book, page, layer, classFolder, class, model)
        -- save json
    files[#files+1] = controller:save(book, page, layer, classFolder, model)
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
end

--
-- Paste entries that have a known class (audio, variable, timer, joint, layer, group).
--
local function pasteMulti(UI, data, class, indexModel, updatedModel, files, book, page, classFolder)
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
      renderAndSave(files, controller, book, page, model.name, classFolder, class, model)
    end
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
end

local function pasteMultiUniqueName(UI, data, class, indexModel, updatedModel, files, book, page, classFolder)
  local controller = mod.controller
  ---
  -- print(json.prettify(indexEntries))
  --
  for i, model in next, entries do
    local entry = util.namesMap[model.name]
    if entry then -- and (data.class == nil or data.class:len() ==0)
      -- print("####", model.name)
      model.name = util.uniqueName(model.name)
      -- print("@@@@", model.name)
      updatedModel, classFolder, class = processModelChange(updatedModel, model, class, data.type, classFolder)
      renderAndSave(files, controller, book, page, model.name, classFolder, class, model)
    end
  end
  finalizeAndExecute(files, updatedModel, book, page, class)
end

local instance = require("commands.kwik.baseCommand").new(
function(params)
  local UI = params.UI
  --  print(name)

  local layer = UI.editor.currentLayer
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

  local classFolder = UI.editor:getClassFolderName(data.class or "")
  local book, page, class = UI.book, UI.page, data.class
  local mod, entries, indexEntries = resolveClipboardEntries(UI, data, class, indexModel)
  local isGroup = (class and class:len() > 0 and class == "group" or data.type == "group")
  --
  --if params.selections then
  if #entries == 1 then
    pasteClassToSelections(data, entries, controller, updatedModel, files, book, page, class, classFolder, selections)
  elseif data.components and data.components.layers then
      if data.class == "" and #data.components.layers > 1 then
        pasteMultiLayers(data, indexModel, updatedModel, files, book, page, class, classFolder)
      elseif data.class == nil and #data.components.layers == 1 then
        pasteMultiLayersClass(UI, data, indexModel, updatedModel, files, book, page, class)
      end
  elseif data.components and data.components.groups then
      if data.class == "" and #data.components.groups > 1 then
        pasteMultiGroups(data, indexModel, updatedModel, files, book, page, class, classFolder)
      elseif data.class == nil and #data.components.groups == 1 then
        pasteMultiGroupsClass(UI, data, indexModel, updatedModel, files, book, page, class)
      end
  elseif data.class == nil then
      pastePage(data, book)
  else
    --
    -- audio, variable etc
    --
    if #entries == 1 then
      pasteMultiUniqueName(UI, data, class, indexModel, updatedModel, files, book, page, classFolder)
    else
      pasteMulti(UI, data, class, indexModel, updatedModel, files, book, page, classFolder)
    end
  end

end)
--
return instance
