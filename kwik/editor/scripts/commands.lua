local M = {}

local json = require("json")
local lfs = require("lfs")
local lustache = require("lustache")
--local formatter = require("formatter")
local archInfo = system.getInfo("architectureInfo")
local isWindows = archInfo == "x86" or archInfo == "x64" or
                 archInfo == "IA64" or archInfo == "ARM"
local util = require(kwikGlobal.ROOT.."editor.util")

local currentScript
local Solar2DPath = system.pathForFile("./", system.ResourceDirectory)

-- Ensure the directory for a relative path in TemporaryDirectory exists.
local function ensureTmpDir(relPath)
  if not relPath then
    return
  end
  local dir = util.getPath(relPath)
  if not dir then
    return
  end
  local parts = {}
  for part in dir:gmatch("[^/\\]+") do
    parts[#parts+1] = part
  end
  if #parts > 0 then
    util.mkdir(unpack(parts))
  end
end

-- Helper function to format paths for Windows and non-Windows systems
local function formatPaths(root, ...)
  local formattedPaths = {}

  if isWindows then
    root = '"'..root:gsub("/", "\\") .. '"'
    for i, path in ipairs({...}) do
      if path then
        formattedPaths[i] = '"'..path:gsub("/", "\\").. '"'
      else
        formattedPaths[i] = nil
      end
    end
  else
    root = root:gsub(" ", "\\ ")
    for i, path in ipairs({...}) do
      if path then
        formattedPaths[i] = path:gsub(" ", "\\ ")
      else
        formattedPaths[i] = nil
      end
    end
  end

  return root, unpack(formattedPaths)
end

local function saveScript(filename, model)
  -- print("saveScript")
  local ext = "command"
  if isWindows then
    ext = "bat"
  end
  --
  local path = system.pathForFile(kwikGlobal.PATH.."editor/scripts/" .. filename .. ext .. ".tmplt", system.ResourceDirectory)
  -- print("", path)
  local file, errorString = io.open(path, "r")
  local cmd = filename .. ext -- create_book.command
  local cmdFile

  if not file then
    print("ERROR: " .. errorString)
  else
    local contents = file:read("*a")
    io.close(file)
    output = lustache:render(contents, model)
    -- print(output)
    output = output:gsub("&#39;", '"')
    output = output:gsub("&#x2F;", "/")
    -- for win
    output = output:gsub("&quot;", '"')
    output = output:gsub("&gt;", '>')

    ensureTmpDir(cmd)
    local path = system.pathForFile(cmd, system.TemporaryDirectory)
    --print(path)
    local file, errorString = io.open(path, "w+")
    if not file then
      print("ERROR: " .. errorString)
    else
      output = string.gsub(output, "\r\n", "\n")
      file:write(output)
      io.close(file)
    end
    if isWindows then
      cmdFile = '"' .. path:gsub("/", "\\") .. '"'
    else
      cmdFile = path:gsub(" ", "\\ ")
    end
  end

  return cmd, cmdFile
end

local function executeScript(filename, model)
  local function runNow()
    local cmd, cmdFile = saveScript(filename, model)
    if isWindows then
      -- print(cmd)
      -- print(cmdFile)
      local command = 'call "'.. system.pathForFile(cmd, system.TemporaryDirectory) .. '"'
      -- local command = 'start /min "" cmd /c /k call "'.. system.pathForFile(cmd, system.TemporaryDirectory) .. '"'
      -- print(command)
      os.execute(command)
      -- os.execute("copy " .. cmdFile .. ' "' .. system.pathForFile("", system.TemporaryDdirectory)..'"' )
      -- os.execute('cd "' .. system.pathForFile("", system.TemporaryDirectory) .. '" && ./' .. cmd)
    else
      -- print("cd " .. system.pathForFile("", system.TemporaryDirectory) .. "; source " .. cmd)
      -- os.execute("cp " .. cmdFile .. ' "' .. system.pathForFile("", system.TemporaryDirectory)..'"')
      os.execute('cd "' .. system.pathForFile("", system.TemporaryDirectory) ..'"'.. "; source " .. cmd)
    end
    return cmd
  end

  -- Unit tests need deterministic file side-effects before assertions run.
  if kwikGlobal and kwikGlobal.unitTest then
    return runNow()
  end

  timer.performWithDelay( 500, function ()
      runNow()
  end )
end

function M.createBook(book, _dst)
  local root = _dst or Solar2DPath
  return executeScript("create_book_bg.", {dst = root, book = book})
  --
  -- prepare application sandbox folder
  --
  -- util.mkdir("App", book)
  -- return M.createPage(book, "page1", root, weight)
end

function M.createPage(book, _index, _page, _root, _weight)
  local root = _root or Solar2DPath
  local dst = root .. "/App/" .. book .. "/index.lua"
  local tmplt = kwikGlobal.RESOUECES_PATH.."template/index.lua"
  local pages = {}
  local weight = _weight or 1 -- for book.index
  --
  -- print("createPage", book, _index, _page, root)
  local scenes = require("App." .. book .. ".index")
  local index = #scenes
  if _page ~= nil and _index == nil then
    for i, v in next, scenes do
      if v == _page then
        index = i
        break
      end
    end
  end
  local page = _page or "page"..(index+1)
  --
  local path = system.pathForFile("App/" .. book .. "/index.lua", system.ResourceDirectory)
  if path then -- lfs.attributes(path)
    -- print("File exists")
    local scenes = require("App." .. book .. ".index")
    for i = 1, #scenes do
      pages[i] = scenes[i]
    end

    -- for i = 1, #scenes do
    --   pages[i] = {name = scenes[1]}
    -- end
    table.insert(pages, index+1,  page)
    -- weight = libUtil.readWeight(path)
  else
    print("Could not get attributes")
    pages[1] =  page
  end
  --
  -- print(tmplt)
  local newIndex = util.saveLua(tmplt, "App/" .. book .. "/index.lua", {pages = pages})
  -- page index
  util.mkdir("App", book, "components", page)

  local updatedModel = util.createIndexModel(nil, nil, nil)
  updatedModel.components.layers[1] = {name = "bg"}
  local newPageIndex = util.renderIndex(book, page, updatedModel)
  ensureTmpDir(newPageIndex)
  newPageIndex = system.pathForFile(newPageIndex, system.TemporaryDirectory)

  local plugin_path = system.pathForFile(kwikGlobal.PATH, system.ResourceDirectory)
  root, newPageIndex, newIndex, plugin_path = formatPaths(root, newPageIndex, newIndex, plugin_path)
  --
  return executeScript(
    "create_page.",
    {dst = root, book = book, page = page, newIndex = newIndex, newPageIndex = newPageIndex, plugin=plugin_path, weight = weight}
  )
end

function M.renamePage(book, page, oldName, newName, _dst)
  local root = _dst or Solar2DPath
  -- assets/images/page1
  -- commands/page1
  -- components/page1

  -- index.lua gsub
  local relNewFile = "App/"..book.."/index.lua"
  ensureTmpDir(relNewFile)
  local newFile = system.pathForFile(relNewFile, system.TemporaryDirectory)
  local path = system.pathForFile("App/" .. book .. "/index.lua", system.ResourceDirectory)
  local contents
  local file = io.open(path, "r")
  if file then
    contents = file:read("*a")
    io.close(file)
    file = nil
  end

  contents = contents:gsub("%f[%w]" .. page .. "%f[%W]", newName)
  --contents = contents:gsub('"' .. page .. '"', '"' .. newName .. '"')
  --print(contents)
  local nfile = io.open(newFile, "w+")
  if nfile then
    contents = nfile:write(contents)
    io.close(nfile)
    nfile = nil
  end

  root, newFile = formatPaths(root, newFile)

  return executeScript("rename_page.", {dst = root, book = book, page = page, newName = newName, newIndex = newFile})
end

function M.copyPage(book, page, newName, _dst)
  local root = _dst or Solar2DPath
  -- assets/images/page1
  -- commands/page1
  -- components/page1

  -- index.lua gsub
  local relNewIndex = "App/"..book.."/index.lua"
  ensureTmpDir(relNewIndex)
  local newIndex = system.pathForFile(relNewIndex, system.TemporaryDirectory)
  local scenes = require("App." .. book .. ".index")
  local model = {}
  for i, v in next, scenes do
    table.insert(model, v)
    if v == page then
      table.insert(model,newName)
    end
  end
  -- if copied to a different book
  if #scenes == #model then
    table.insert(model,newName)
  end
  --
  local path = system.pathForFile(kwikGlobal.RESOUECES_PATH.."template/index.lua", system.ResourceDirectory)
  local file, errorString = io.open(path, "r")
  if not file then
    print("ERROR: " .. errorString)
  else
    local contents = file:read("*a")
    io.close(file)
    output = lustache:render(contents, {pages=model})
    output = output:gsub("&#39;", '"')
    output = output:gsub("&#x2F;", "/")

    local nfile = io.open(newIndex, "w+")
    if nfile then
      contents = nfile:write(output)
      io.close(nfile)
      nfile = nil
    end
  end

  root, newIndex = formatPaths(root, newIndex)

  return executeScript("copy_page.", {dst = root, book = book, page = page, newName = newName, newIndex = newIndex})
end

function M.removePages(book, pages, _dst)
  local root = _dst or Solar2DPath

  local relNewIndex = "App/"..book.."/index.lua"
  ensureTmpDir(relNewIndex)
  local newIndex = system.pathForFile(relNewIndex, system.TemporaryDirectory)
  local scenes = require("App." .. book .. ".index")
  local newScenes = {}
  for i, v in next, scenes do
    local isDelete = false
    for ii, vv in next, pages do
      if vv == v then
        -- print("let's delete",vv)
        isDelete = true
        break
      end
    end
    if not isDelete then
      -- print(v)
      table.insert(newScenes,v)
    end
  end

  local path = system.pathForFile(kwikGlobal.RESOUECES_PATH.."template/index.lua", system.ResourceDirectory)
  local file, errorString = io.open(path, "r")
    if not file then
    print("ERROR: " .. errorString)
  else
    local contents = file:read("*a")
    io.close(file)
    local output = lustache:render(contents, {pages = newScenes})
    output = output:gsub("&#39;", '"')
    output = output:gsub("&#x2F;", "/")

    local nfile = io.open(newIndex, "w+")
    if nfile then
      contents = nfile:write(output)
      io.close(nfile)
      nfile = nil
    end
  end

  local files = {}
  for i, page in next, pages do
    table.insert(files, "App/" .. book .. "/components/"..page)
    table.insert(files, "App/" .. book .. "/commands/"..page)
    table.insert(files, "App/" ..book.."/assets/images/"..page)
    table.insert(files, "App/" ..book.."/models/"..page)
    table.insert(files, "App/" ..book.."/"..page..".lua")
  end
  --
  --
  local  root, commands = M.deleteFiles(files)
  newIndex = formatPaths(newIndex)

  --
  -- for undo
  --
  local model = {}
  for i, file in next, files do
    model[#model+1] = {file=file}
  end
  table.insert(model, {file = "App/"..book.."/index.lua"})
  local cmd, cmdFile = saveScript("undo_lua.", {dst = root, files = model})
  --
  return executeScript("delete_pages.", {dst = root, book = book, page = page, cmd = commands, newIndex = newIndex})

end

local function backupFiles(files, _dst)
  local root = _dst or Solar2DPath
  -- print("backupFiles", #files)
  --
  -- cp (system.TemporaryDirectory)copy_lua.command ( system.ResourceDirectory)../copy_lua.command
  -- cd (system.ResourceDirectory)..; source copy_lua.command
  --
  local entries = {}
  for i = 1, #files do
    -- print(files[i])
    if files[i] then
      local src = system.pathForFile(files[i], system.TemporaryDirectory)
      --local dst = system.pathForFile(nil, system.ResourceDirectory )
      local dir = util.getPath(files[i])
      local dst = files[i]
      if isWindows then
        dst = '"' .. dst:gsub("/", "\\") .. '"'
        entries[#entries + 1] = {file = dst}
      else
        src = src:gsub(" ", "\\ ")
        dst = dst:gsub(" ", "\\ ")
        dir = dir:gsub(" ", "\\ ")
        -- print ("cp "..tmp.." "..pathDst)
        entries[#entries + 1] = {file = dst}
      end
    end
  end
  if #entries > 0 then
    root = formatPaths(root)
    --
    local cmd, cmdFile = saveScript("undo_lua.", {dst = root, files = entries})
    ---
    executeScript("backup_lua.", {dst = root, files = entries})
  end
end

local function copyFiles(files, _dst)
  local root = _dst or Solar2DPath
  --
  -- cp (system.TemporaryDirectory)copy_lua.command ( system.ResourceDirectory)../copy_lua.command
  -- cd (system.ResourceDirectory)..; source copy_lua.command
  --
  local commands = {}
  for i = 1, #files do
    -- print(files[i])
    local src = system.pathForFile(files[i], system.TemporaryDirectory)
    --local dst = system.pathForFile(nil, system.ResourceDirectory )
    local dir = util.getPath(files[i])
    local dst = files[i]
    local tmp
    if isWindows then
      local dirPath = dst:gsub("/", "\\")
      local dirFolder = util.getPath(dirPath)

      -- Create a single command that creates directory structure recursively
      -- The /s option in md (mkdir) creates all intermediate directories if they don't exist
      if dirFolder and dirFolder ~= "" then
        commands[#commands + 1] = "if not exist \"" .. dirFolder .. "\" md \"" .. dirFolder .. "\" 2>nul"
      end

      tmp =  '"' .. src .. '"  "' .. dst..'"'
      tmp = "copy " ..tmp:gsub("/", "\\")
      commands[#commands + 1] = tmp
    else
      src = src:gsub(" ", "\\ ")
      dst = dst:gsub(" ", "\\ ")
      dir = dir:gsub(" ", "\\ ")
      tmp = "mkdir -p " .. dir .. ";cp " .. src .. " " .. dst
      -- tmp = tmp:gsub('/','')

      -- print ("cp "..tmp.." "..pathDst)
      commands[#commands + 1] = tmp
    end
  end
  --
  root = formatPaths(root)
  return root, commands
end

local function toBoolean(value, defaultValue)
  if value == nil then
    return defaultValue
  end
  if type(value) == "boolean" then
    return value
  end
  local asString = tostring(value)
  return asString == "true" or asString == "1"
end

local function toNumberOr(value, defaultValue)
  local n = tonumber(value)
  if n == nil then
    return defaultValue
  end
  return n
end

local function toNilString(value)
  if value == nil then
    return "nil"
  end
  local asString = tostring(value)
  if asString == "" then
    return "nil"
  end
  return asString
end

local function loadLayerDefaults()
  local path = kwikGlobal.RESOUCES.."template.components.pageX.layer.defaults.properties"
  local ok, data = pcall(require, path)
  if not ok then
    print("Failed to load layer defaults", path)
    return {}
  end
  return util.copyTable(data)
end

local function loadGroupDefaults()
  local path = kwikGlobal.RESOUCES.."template.components.pageX.group.defaults.group"
  local ok, data = pcall(require, path)
  if not ok then
    print("Failed to load group defaults", path)
    return {}
  end
  return util.copyTable(data)
end

local function buildImageModel(page, layerName, imageEntry)
  local defaults = loadLayerDefaults()
  local props = defaults.properties or {}
  local width = toNumberOr(imageEntry.width, toNumberOr(props.width, 100))
  local height = toNumberOr(imageEntry.height, toNumberOr(props.height, 100))
  local x = toNumberOr(imageEntry.x, toNumberOr(props.x, display.contentCenterX))
  local y = toNumberOr(imageEntry.y, toNumberOr(props.y, display.contentCenterY))
  local halfWidth = width / 2
  local halfHeight = height / 2

  local model = {
    name = layerName,
    parent = "",
    page = page,
    kind = props.kind or "image",
    type = props.type or "png",
    blendMode = props.blendMode or "normal",
    opacity = toNumberOr(props.alpha, 1) * 100,
    bounds = {
      left = x - halfWidth,
      right = x + halfWidth,
      top = y - halfHeight,
      bottom = y + halfHeight
    },
    scaleW = toNumberOr(imageEntry.scaleX, toNumberOr(props.xScale, 1)),
    scaleH = toNumberOr(imageEntry.scaleY, toNumberOr(props.yScale, 1)),
    rotation = toNumberOr(imageEntry.rotation, toNumberOr(props.rotation, 0)),
    layerAsBg = toBoolean(props.layerAsBg, false),
    kwk = toBoolean(props.isSharedAsset, false),
    attachToEdge = props.attachToEdge or "",
    randXStart = toNilString(props.randXStart),
    randXEnd = toNilString(props.randXEnd),
    randYStart = toNilString(props.randYStart),
    randYEnd = toNilString(props.randYEnd),
    infinity = {
      enabled = false,
      speed = 1,
      distance = 0,
      direction = "right"
    },
    contents = props.text or "",
    font = props.font or "",
    fontSize = toNumberOr(props.fontSize, 16),
    alignment = props.align or "",
    orientation = "",
    imagePath = imageEntry.path,
    originalPath = imageEntry.originalPath
  }
  return model
end

local function layerNameFromImage(imageEntry, fallback)
  local path = imageEntry and (imageEntry.path or imageEntry.originalPath) or nil
  local filename = path and path:match("([^/\\]+)$") or nil
  if filename and filename:len() > 0 then
    local base = filename:gsub("%.[^%.]+$", "")
    if base:len() > 0 then
      return base
    end
  end
  if fallback and tostring(fallback):len() > 0 then
    return tostring(fallback)
  end
  local id = imageEntry and imageEntry.id or nil
  if id ~= nil then
    return "layer_" .. tostring(id)
  end
  return "layer"
end

local function hasNamedEntry(entries, name)
  for i = 1, #entries do
    if entries[i] and entries[i].name == name then
      return true
    end
  end
  return false
end

local function getGroupModel(groupEntry, imagesById)
  local defaults = loadGroupDefaults()
  local properties = util.copyTable(defaults.properties or {})
  properties.alpha = toNumberOr(properties.alpha, 1)
  properties.xScale = toNumberOr(groupEntry and groupEntry.scaleX, toNumberOr(properties.xScale, 1))
  properties.yScale = toNumberOr(groupEntry and groupEntry.scaleY, toNumberOr(properties.yScale, 1))
  properties.rotation = toNumberOr(groupEntry and groupEntry.rotation, toNumberOr(properties.rotation, 0))
  properties.x = groupEntry and groupEntry.x or properties.x
  properties.y = groupEntry and groupEntry.y or properties.y
  properties.isLuaTable = toBoolean(properties.isLuaTable, false)

  local members = {}
  local ids = groupEntry and groupEntry.imageIds or {}
  for i = 1, #ids do
    local memberName = imagesById and imagesById[ids[i]]
    if memberName then
      members[#members + 1] = memberName
    end
  end

  local id = groupEntry and groupEntry.id or 1
  local groupName = "group_" .. tostring(id)
  return groupName, {
    name = groupName,
    members = members,
    properties = properties,
    type = "group",
    layerProps = {name = groupName}
  }
end

function M.createLayer(book, page, index, layer, _props)
  local files = {}
  local scene = require("App." .. book .. "." .. page)
  local updatedModel = util.createIndexModel(scene.model)
  local entry = {}
  entry[layer] = {}
  --
  table.insert(updatedModel.layers, index, entry)
  --
  local props =
    _props or
    {name = layer, shape = "rect", x = display.contentCenterX, y = display.contentCenterY, width = 100, height = 100}
  local controller = require(kwikGlobal.ROOT.."editor.controller.index")
  --
  files[#files + 1] = controller:renderIndex(book, page, updatedModel)
  files[#files + 1] = controller:saveIndex(book, page, layer, nil, updatedModel)
  -- save lua
  files[#files + 1] = controller:render(book, page, layer, "layers", "shape", props)
  -- save json
  files[#files + 1] = controller:save(book, page, layer, nil, props)
  ---
  local  root, commands = copyFiles(files)
  return executeScript("copy_lua.", {dst = root, cmd = commands})
end

function M.createLayerImage(book, page, index, layerName, imageEntry, _dst)
  local files = {}
  local scene = require("App." .. book .. "." .. page)
  local updatedModel = util.createIndexModel(scene.model)
  local resolvedLayerName = layerNameFromImage(imageEntry, layerName)
  local entry = {name = resolvedLayerName}
  local at = index or (#updatedModel.components.layers + 1)
  table.insert(updatedModel.components.layers, at, entry)

  local model = buildImageModel(page, resolvedLayerName, imageEntry or {})
  local controller = require(kwikGlobal.ROOT.."editor.controller.index")

  files[#files + 1] = controller:renderIndex(book, page, updatedModel)
  files[#files + 1] = controller:saveIndex(book, page, nil, nil, updatedModel)
  files[#files + 1] = controller:render(book, page, resolvedLayerName, "layer", "image", model)
  files[#files + 1] = controller:save(book, page, resolvedLayerName, nil, model)

  local root, commands = copyFiles(files, _dst)
  return executeScript("copy_lua.", {dst = root, cmd = commands})
end

M.cresteLayerImage = M.createLayerImage

function M.createGroup(book, page, index, groupEntry, imagesById, _dst)
  local files = {}
  local scene = require("App." .. book .. "." .. page)
  local updatedModel = util.createIndexModel(scene.model)
  local groupName, groupModel = getGroupModel(groupEntry, imagesById)
  local at = index or (#updatedModel.components.groups + 1)

  table.insert(updatedModel.components.groups, at, {name = groupName})

  local controller = require(kwikGlobal.ROOT.."editor.controller.index")
  files[#files + 1] = controller:renderIndex(book, page, updatedModel)
  files[#files + 1] = controller:saveIndex(book, page, nil, nil, updatedModel)
  files[#files + 1] = controller:renderPage(book, page, "group", groupName, groupModel)
  files[#files + 1] = controller:save(book, page, groupName, nil, groupModel)

  local root, commands = copyFiles(files, _dst)
  return executeScript("copy_lua.", {dst = root, cmd = commands})
end

function M.createFromLayout(book, page, layout, _dst, _indexModel)
  local files = {}
  local scene = require("App." .. book .. "." .. page)
  local updatedModel = _indexModel or util.createIndexModel(scene.model)
  local controller = require(kwikGlobal.ROOT.."editor.controller.index")
  local imagesById = {}

  local images = (layout and layout.images) or {}
  for i = 1, #images do
    local imageEntry = images[i]
    local resolvedLayerName = layerNameFromImage(imageEntry, nil)
    if not hasNamedEntry(updatedModel.components.layers, resolvedLayerName) then
      table.insert(updatedModel.components.layers, {name = resolvedLayerName})
    end
    imagesById[imageEntry.id] = resolvedLayerName

    local model = buildImageModel(page, resolvedLayerName, imageEntry)
    files[#files + 1] = controller:render(book, page, resolvedLayerName, "layer", "image", model)
    files[#files + 1] = controller:save(book, page, resolvedLayerName, nil, model)
  end

  local groups = (layout and layout.groups) or {}
  for i = 1, #groups do
    local groupEntry = groups[i]
    local groupName, groupModel = getGroupModel(groupEntry, imagesById)
    if not hasNamedEntry(updatedModel.components.groups, groupName) then
      table.insert(updatedModel.components.groups, {name = groupName})
    end
    files[#files + 1] = controller:renderPage(book, page, "group", groupName, groupModel)
    files[#files + 1] = controller:save(book, page, groupName, nil, groupModel)
  end

  files[#files + 1] = controller:renderIndex(book, page, updatedModel)
  files[#files + 1] = controller:saveIndex(book, page, nil, nil, updatedModel)

  local root, commands = copyFiles(files, _dst)
  return executeScript("copy_lua.", {dst = root, cmd = commands})
end

function M.createLayerWithClass(book, page, layer, class, _dst)
end

local function renameInIndex(book, page, oldName, newName, _dst)
  local newFile = system.pathForFile("App/" ..book.. "/"..page..".lua", system.TemporaryDirectory)
  local path    = system.pathForFile("App/" ..book.. "/"..page..".lua", system.ResourceDirectory)
  local contents
  local file = io.open(path, "r")
  if file then
    contents = file:read("*a")
    io.close(file)
    file = nil
  end

  -- print('"' .. oldName .. '"', '"' .. newName .. '"', contents)
  --
  -- name in index.lua, use gsub
  --
  -- contents = contents:gsub('"' .. oldName .. '"', '"' .. newName .. '"')
  contents = contents:gsub("%f[%w]"..oldName.."%f[%W]", newName)
  --
  util.mkdir("App", book)
--
  local nfile = io.open(newFile, "w+")
  if nfile then
    contents = nfile:write(contents)
    io.close(nfile)
    nfile = nil
  end

  newFile = formatPaths(newFile)
  return newFile
end

function M.renameLayer(book, page, layer, newName, _dst)
  local root = _dst or Solar2DPath
  local newFile = renameInIndex(book, page, layer, newName, _dst)
  --
  -- layer.lua and layer_xxx.lua
  --
  local classEntries = {}
  local scene = require("App." .. book .. "." .. page)
  local model = util.selectFromIndexModel(scene.model, {layer})
  -- print(json.encode(model))
  if model and model.value then
    for k, v in pairs(model.value) do
      -- print(k, v)
      if k == "class" then
        for i, class in next, v do
          classEntries[#classEntries+1] = class
          -- print("", class)
        end
      end
    end
  end

  root = formatPaths(root)

  return executeScript(
    "rename_layer.",
    {dst = root, book = book, page = page, layer = layer, newName = newName, newIndex = newFile, class = classEntries}
  )
end

function M.renameAudio(book, page, type, oldName, newName, _dst)
  local root = _dst or Solar2DPath
  local newFile = renameInIndex(book, page, oldName, newName, _dst)
  local subclass = "short"
  if type =="audio/long" then
    subclass = "long"
  end
  root = formatPaths(root)
  return executeScript(
    "rename_audio.",
    {dst = root, book = book, page = page, audio =oldName, newName = newName, newIndex = newFile, subclass = subclass}
  )
end

function M.renameGroup(book, page, oldName, newName, _dst)
  local root = _dst or Solar2DPath
  local newFile = renameInIndex(book, page, oldName, newName, _dst)
  -- collect any class entries referencing this group (same logic as renameLayer)
  local classEntries = {}
  local scene = require("App." .. book .. "." .. page)
  local model = util.selectFromIndexModelForGroups(scene.model, {oldName})

  if model and model.value then
    for k, v in pairs(model.value) do
      if k == "class" then
        for i, class in next, v do
          classEntries[#classEntries + 1] = class
        end
      end
    end
  end

  root = formatPaths(root)
  return executeScript(
    "rename_group.",
    {dst = root, book = book, page = page, group = oldName, newName = newName, newIndex = newFile, class = classEntries}
  )
end

function M.renameTimer(book, page, oldName, newName, _dst)
  local root = _dst or Solar2DPath
  local newFile = renameInIndex(book, page, oldName, newName, _dst)
  root = formatPaths(root)
  return executeScript(
    "rename_timer.",
    {dst = root, book = book, page = page, timer =oldName, newName = newName, newIndex = newFile}
  )
end

function M.renameJoint(book, page, oldName, newName, _dst)
  local root = _dst or Solar2DPath
  local newFile = renameInIndex(book, page, oldName, newName, _dst)
  root = formatPaths(root)
  return executeScript(
    "rename_joint.",
    {dst = root, book = book, page = page, joint =oldName, newName = newName, newIndex = newFile}
  )
end

function M.renameVarialble(book, page, oldName, newName, _dst)
  local root = _dst or Solar2DPath
  local newFile = renameInIndex(book, page, oldName, newName, _dst)
  root = formatPaths(root)
  return executeScript(
    "rename_variable.",
    {dst = root, book = book, page = page, variable =oldName, newName = newName, newIndex = newFile}
  )
end

function M.deleteBook(book, _dst)
  local root = _dst or Solar2DPath
  local relNewFile = "main.lua"
  ensureTmpDir(relNewFile)
  local newFile = system.pathForFile(relNewFile, system.TemporaryDirectory)
  local path    = system.pathForFile("main.lua", system.ResourceDirectory)
  local contents
  local file = io.open(path, "r")
  if file then
    contents = file:read("*a")
    io.close(file)
    file = nil
  end

  -- print('"' .. oldName .. '"', '"' .. newName .. '"', contents)
  --
  -- name in index.lua, use gsub
  --
  contents = contents:gsub('"' .. oldName .. '"', '"' .. newName .. '"')
  --
  local nfile = io.open(newFile, "w+")
  if nfile then
    contents = nfile:write(contents)
    io.close(nfile)
    nfile = nil
  end
  root, newFile = formatPaths(root, newFile)
  return executeScript(
    "delete_book.",
    {dst = root, book = book}
  )
end


function M.renameBook(book, page, oldName, newName, _dst)
  local root = _dst or Solar2DPath
  local relNewFile = "main.lua"
  ensureTmpDir(relNewFile)
  local newFile = system.pathForFile(relNewFile, system.TemporaryDirectory)
  local path    = system.pathForFile("main.lua", system.ResourceDirectory)
  local contents
  local file = io.open(path, "r")
  if file then
    contents = file:read("*a")
    io.close(file)
    file = nil
  end

  -- print('"' .. oldName .. '"', '"' .. newName .. '"', contents)
  --
  -- name in index.lua, use gsub
  --
  contents = contents:gsub('"' .. oldName .. '"', '"' .. newName .. '"')
  --
  local nfile = io.open(newFile, "w+")
  if nfile then
    contents = nfile:write(contents)
    io.close(nfile)
    nfile = nil
  end
  root, newFile = formatPaths(root, newFile)
  return executeScript(
    "rename_book.",
    {dst = root, book = book, newName = newName, newMain = newFile}
  )
end

--------------------------------------------------------
-- this publish () is for timer & group with own save()
--  append is a function implemented in the local save function
--
--     props.updatedModel= util.createIndexModel(props.UI.scene.model)
--     props.append = function(value, index)
--       local dst = props.updatedModel.components.timers or {}
--       if index then
--          dst[index] = value
--       else
--          dst[#dst + 1] = value
--       end
--     end
--
--
local function getModelFrom(args)
  local ret = {name=nil, properties={}}
  local selected = args.selected or {} -- args.selectbox.selection
  local append = args.append -- args.updatedModel.components.timers or {}
  local isNew = args.isNew

  ret.class = args.class
  ret.layer = args.layer
  ret.actions = args.actions

  -- local model = {
  --   index = selected.index
  -- }
  --
  -- TODO
  --

  ret.name = args.name or args.newName

  ---[[
  for k, entries in pairs(args.props ) do
    -- print("", k, type(entries))
    if k =="properties" then
      for i, v in next, entries do
        if type(v) ~= "table" then
          return print("Error properties are not like {{name=, v=}}")
        end
        if v.name == "_name" then
          ret.name = v.value
        elseif v.name == "_type" then
          ret.properties.type = v.value
        elseif v.name == "_target" then
          ret.properties.target = v.value
        elseif v.name == "_file" then
          ret.properties.file = v.value
        else
          if v.value == "" then
            ret.properties[v.name] = "NIL"
          else
            if v.name then
              ret.properties[v.name] = v.value
            end
          end
        end
      end
    else
      ret[k] = entries
    end
  end
  --
  -- props.actionName
  -- props.actionName = actionbox.selectedTextLabel
  --
  -- TODO check if name is not duplicated or not
  ---
  -- Append the new entry to components.{timers, variables ...} in index.lua
  ret.index = selected.index
  if append and ret.name then
    if isNew or selected.index == nil then
      append(ret.name)
    else
      append(ret.name, ret.index)
    end
    --
  end
--]]
  return ret
end

local function saveSelection(book, page, selections)
  -- Data (string) to write
  local saveData = {book = book, page = page, selections = selections}

  -- Path for the file to write
  local path = system.pathForFile("kwik.json", system.ApplicationSupportDirectory)

  -- Open the file handle
  local file, errorString = io.open(path, "w")

  if not file then
    -- Error occurred; output the cause
    print("ERROR: " .. errorString)
  else
    -- Write data to file
    file:write(json.encode(saveData))
    -- Close the file handle
    io.close(file)
  end

  file = nil
end

local pageTools = table:mySet {"page", "timer", "group", "variable"}
local classWithAssets = table:mySet {"audio", "video", "sprite", "particles", "www", "thumbnail", "font"}
--
function M.publish(UI, args, controller, decoded)
  local book = args.book or UI.editor.currentBook
  local page = args.page
  local updatedModel = args.updatedModel
  local layer = args.layer or UI.editor.currentLayer
  local class = args.class -- timer
  local suffx = args.suffix
  --local actionbox = args.actionbox
  -- local name = args.name -- args.selected.timer
  --
  -- print(args.model)
  local modelBase  -- getModelFrom uses args.props.properties
  if args.props.properties  and #args.props.properties > 0 then
    modelBase = getModelFrom(args)
  else
    modelBase = args.model  or args.props
  end
  ---
  -- local _dump = util.copyTable(modelBase)
  -- print(json.encode(_dump))
  -- print(json.prettify(modelBase))

  local files = {}
  --
  if UI.editor.currentActionForSave  then
    local name, actions, controller = UI.editor.currentActionForSave()
    table.insert(updatedModel.commands, name)
    files[#files+1] = controller:render(book, page, name, actions)
    -- save json
    files[#files+1] = controller:save(book, page, name, {name=name, actions = actions})
    UI.editor.currentActionForSave = nil
  end
  --
  files[#files + 1] = util.renderIndex(book, page, updatedModel)
  files[#files + 1] = util.saveIndex(book, page, layer, class, updatedModel)
  --
  if pageTools[class] then
    -- local classFolder = class
    -- save lua
    files[#files + 1] = controller:renderPage(book, page, class, modelBase.name, modelBase)
    -- save json
    files[#files + 1] = controller:save(book, page, class, modelBase.name, modelBase)
  else
    --
    --  'shape' class will be avairable and expected here for creating a new layer if isNew
    --  for modifying a layer model will have a class value as 'image' when created by UXP plugin.
    --
    local classFolder = args.class and UI.editor:getClassFolderName(args.class) or nil
    -- print(classFolder)
    -- save lua
    -- print("@@@", modelBase.name)
    files[#files + 1] = controller:render(book, page, layer, classFolder, class, modelBase, suffix)
    -- save json
    files[#files + 1] = controller:save(book, page, layer, classFolder, decoded or modelBase, suffix) -- decoded will be nil
    -- save asset
    if classWithAssets[class] then
      files[#files + 1] = controller:renderAssets(book, page, layer, classFolder, class, modelBase)
    end
  end
    -- save the lastSelection
  saveSelection(book, page, {{name = layer, class = class, suffix=suffix}})
  -- publish
  backupFiles(files)
  --
  local  root, commands = copyFiles(files)
  return executeScript("copy_lua.", {dst = root, cmd = commands})
end

function M.publishForSelections(UI, args, controller, decoded)
  --
  --[[
  print("---args.props----")
  for k, v in pairs(args.props) do print("", k, v) end
  if args.actions then
    print("---args.actions----")
    for k, v in pairs(args.actions) do print("", k, v) end
    end
  print("---decoded----")
  for k, v in pairs(decoded) do print("", k, v) end
  --]]

  local files = {}
  local class = (args.class or "layer"):lower()
  local classFolder = UI.editor:getClassFolderName(class)
  local suffix = args.suffix or ""
  -------------
  local book = args.book or UI.editor.currentBook
  local page = args.page or UI.page
  local layer = args.layer or UI.editor.currentLayer or args.props.properties.target

  -- print("publishForSelections", book, page, layer, class, suffix)
  -- print("", "classFolder="..classFolder)

  -- print(json.encode(args))
  local models = {}, modelBase  -- getModelFrom uses args.props.properties
  if args.props.properties and #args.props.properties > 0 then
    modelBase = getModelFrom(args)
  else
    modelBase = args.modelBase  or args.props
  end
  --
  modelBase.class = class
  -- print("---modelBase----", modelBase)
  -- for k, v in pairs(modelBase) do print("", k, v) end
  -- if modelBase.properties then
  --   for k, v in pairs(modelBase.properties) do print("properties", k, v) end
  -- end
  -- if modelBase.actions then
  --   for k, v in pairs(modelBase.actions) do print("actions", k, v) end
  -- end

  ---------
  --- Update App/book/pageX.lua modelBase/pageX/index.json
  local scene = require("App." .. book .. "." .. page)
  local updatedModel = scene.model
  -- print(json.encode(updatedModel))
  local selections = UI.editor.selections or {}
  if #selections == 0 and UI.editor.currentLayer:len() == 0 then
    -- cueentLayer is not set when user selecting an asset like particle, and use activeProp to set the target
    -- print(UI.editor.selections, UI.editor.currentLayer:len(), UI.editor.currentClass)
    local target =  modelBase.properties.target or modelBase.properties._target
    if target == nil or target:len() == 0 then
       native.showAlert( "alert", "Please select a layer or _target for creating a component")
      return false
    else
      selections =  {{text=target, class =UI.editor.currentClass, layer=target, suffix = UI.editor.currentSuffix }}
    end
  else
    -- selections = {{text=UI.editor.currentLayer, class =UI.editor.currentClass, layer=UI.editor.currentLayer }}
    -- print(json.prettify(selections))

    -- get propperteis from each selection, and overrite it with modelBase


  end
  -- print("@@@@", layer, #selections)
  for i, obj in next, selections do
    if obj.parentObj then
      -- class has been set, so the layer == "witch/en/button"
      layer = util.getLayerPath(obj)
    elseif obj.layer or obj.name then
      layer = obj.layer or obj.name
    end
    modelBase.layer = layer
    modelBase.name = obj.layer or obj.name
    -- print("@@@@", layer, modelBase.layer)
    local groupType =  modelBase.properties and (modelBase.properties._type or modelBase.properties.type) or nil
    updatedModel = util.updateIndexModel(updatedModel, modelBase.layer, class, groupType)
    -- print(json.prettify(updatedModel))

    if #selections > 1 then
      -- modifying multiple selections of layer properties or class properties
      local asset = nil
      local isNew = false -- notice this!      --
      models[i] = controller:loadLua(
        UI.editor.currentBook,
        UI.page,
        layer,
        class,
        isNew,
        UI.editor.currentType,
        UI.editor.currentClassSuffix)
      -- models[i].properties needs to be overwritten with modelBase.properties
      if models[i] and modelBase.properties then
        for k, v in pairs(modelBase.properties) do
          if v ~= nil then
            models[i].properties[k] = v
          end
        end
      else
        -- setting a class to selections
        models[i] = modelBase
      end
    else
      -- case of singale selection
      models[i] = modelBase
    end
    --- save json
    -----------
    -- print(book, page, modelBase.layer, classFolder, args.index)
    if modelBase.index then
      decoded[modelBase.index] = models[i]
    else
      decoded = models[i]
    end
    -- decoded[models[i].index].properties = models[i].properties
    -- decoded[models[i].index].actionName = models[i].actionName
    -- decoded[models[i].index].name=models[i].name
    --
    -- print(json.prettify(models[i]))
    -- save lua
    files[#files + 1] = controller:render(book, page, models[i].layer, classFolder, class, models[i], suffix)
    -- save json
    files[#files + 1] = controller:save(book, page, models[i].layer, classFolder, decoded, suffix)
    -- save asset
    if classWithAssets[class] then
      files[#files + 1] = controller:renderAssets(book, page, models[i].layer, classFolder, class, models[i])
    end
  end
  ---
  -- print(json.encode(updatedModel))

  local renderdModel = util.createIndexModel(updatedModel)
  -- print("------------------------------")
  -- print(json.prettify(renderdModel))

  --
  if UI.editor.currentActionForSave  then
    local name, actions, controller = UI.editor.currentActionForSave()
    table.insert(renderdModel.commands, name)
    files[#files+1] = controller:render(book, page, name, actions)
    -- save json
    files[#files+1] = controller:save(book, page, name, {name=name, actions = actions})
    UI.editor.currentActionForSave = nil
  end

  files[#files + 1] = controller:renderIndex(book, page, renderdModel)
  files[#files + 1] = controller:saveIndex(book, page, nil, nil, renderdModel)
  --
  saveSelection(book, page, selections)
  ----------
  backupFiles(files)
  --
  local  root, commands = copyFiles(files)
  return executeScript("copy_lua.", {dst = root, cmd = commands})
end

function M.delete_(UI)
  for i, obj in next, UI.editor.selections do
    local class, name
    for k, v in pairs(pageTools) do
      name = obj[k]
      if name ~= nil then
        class = k
        -- print("", k, name)
        break
      end
    end
    if name == nil then
      print("", obj.layer, obj.class)
      name = obj.layer
      class = obj.class
    else
      -- as audio imer, variable,
      -- print("", class, name)
    end
    ---
    -- removeFromIndex, deleteFile
  end
end

function M.delete(files)
  local  root, commands = M.deleteFiles(files)
  return executeScript("delete_lua.", {dst = root, cmd = commands})
end

function M.getScript()
  return currentScript
end

----
function M.openEditorByPath(_path)
  local path =
    system.pathForFile(_path, system.ResourceDirectory)
  local cmd = "code " .. path
  os.execute(cmd)
end

function M.openEditorForCommand(book, page, name)
  local path =
    system.pathForFile("App/" .. book .. "/commands/" .. page .. "/" .. name .. ".lua", system.ResourceDirectory)
  local cmd = "code " .. path
  os.execute(cmd)
end

function M.openEditorForAudio(book, page, name, subclass)
  local path =
    system.pathForFile("App/" .. book .. "/components/" .. page .. "/audios/"..subclass.."/" .. name .. ".lua", system.ResourceDirectory)
  local cmd = "code " .. path
  os.execute(cmd)
end

-- type == audios, groups, page, timers, variables
function M.openEditor(book, page, type, name)
  local path =
    system.pathForFile(
    "App/" .. book .. "/components/" .. page .. "/" .. type .. "/" .. name .. ".lua",
    system.ResourceDirectory
  )
  local cmd = "code " .. path
  os.execute(cmd)
end

function M.openEditorForLayer(book, page, layer, class, type)
  -- print("openEditorForLayer", book, page, layer, class, type)
  local path = system.pathForFile("App/" .. book, system.ResourceDirectory)
  if class and class:len() > 3 and class ~= layer then
    if type == "group" then
      path = path .. "/components/" .. page .. "/groups/" .. layer .. "_" .. class .. ".lua"
    else
      path = path .. "/components/" .. page .. "/layers/" .. layer .. "_" .. class .. ".lua"
    end
  elseif layer == "index" then
    path = path .. "/" .. page .. ".lua"
  else
    if type == "group" then
      path = path .. "/components/" .. page .. "/groups/" .. layer .. ".lua"
    elseif type == "timer" then
     path = path .. "/components/" .. page .. "/timers/" .. layer .. ".lua"
    elseif type == "variable" then
      path = path .. "/components/" .. page .. "/variables/" .. layer .. ".lua"
    elseif type == "joint" then
      path = path .. "/components/" .. page .. "/joints/" .. layer .. ".lua"
      else
      path = path .. "/components/" .. page .. "/layers/" .. layer .. ".lua"
    end
  end
  --
  -- local url = "vscode://file/" .. path
  -- if ( system.canOpenURL( url ) ) then
  --     system.openURL( url )
  -- else
  --     print( "WARNING: Facebook app is not installed!" )
  -- end
  --
  local cmd = "code " .. path
  os.execute(cmd)
end

function M.openFinder(book, folder)
  local path = system.pathForFile("App/" .. book .. "/assets/" .. folder, system.ResourceDirectory)
  local cmd = "open " .. path
  os.execute(cmd)
end

local function deleteFiles(files, _dst)
  local root = _dst or Solar2DPath
  --
  -- cp (system.TemporaryDirectory)copy_lua.command ( system.ResourceDirectory)../copy_lua.command
  -- cd (system.ResourceDirectory)..; source copy_lua.command
  --
  local commands = {}
  for i = 1, #files do
    -- print(files[i])
    --local src = system.pathForFile(files[i], system.TemporaryDirectory)
    local src = system.pathForFile(files[i], system.ResourceDirectory )
    local dir = util.getPath(files[i])
    local dst = files[i]
    local tmp
    if isWindows then
      tmp =  src .. " " .. src..".bak"
      tmp = "move " ..'"' .. tmp:gsub("/", "\\") .. '"'
      commands[#commands + 1] = tmp
    elseif src then
      src = src:gsub(" ", "\\ ")
      dst = dst:gsub(" ", "\\ ")
      dir = dir:gsub(" ", "\\ ")
      tmp = "mv " .. src .." "..src..".bak"
      -- tmp = "mkdir -p " .. dir .. ";cp " .. src .. " " .. dst
      -- tmp = tmp:gsub('/','')

      -- print (tmp)
      commands[#commands + 1] = tmp
    end
  end

  root = formatPaths(root)
  return root, commands
end

function M.executeCopyFiles(files, _dst)
  local dst, commands = copyFiles(files, _dst)
  executeScript("copy_lua.", {dst = dst, cmd = commands})
end

-- Copy asset files already present in the resource directory from one relative path to another.
-- srcPath and dstPath are relative to Solar2DPath (the resource directory root).
-- Each entry in assetPairs is {src=..., dst=...[, isGlob=true]}.
-- When isGlob=true the src is treated as a directory and copied recursively.
function M.copyAssetFiles(assetPairs)
  if not assetPairs or #assetPairs == 0 then return end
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
  if #commands > 0 then
    local root = formatPaths(Solar2DPath)
    executeScript("copy_lua.", {dst = root, cmd = commands})
  end
end

function M.deleteFiles(files, _dst)
  return deleteFiles(files, _dst)
end

M.copyFiles = copyFiles
M.backupFiles = backupFiles
M.saveSelection = saveSelection

return M
