local name = ...
local parent, root = newModule(name)

local json = require("json")
local scripts = require(kwikGlobal.ROOT.."editor.scripts.commands")

local function resolveSavePath(book, page)
  local relative = "App/" .. book .. "/assets/images/" .. page

  local pageLuaRel = "App/" .. book .. "/" .. page .. ".lua"
  local pageLua = system.pathForFile(pageLuaRel, system.ResourceDirectory)
  if pageLua then
    local token = pageLuaRel
    local startAt = pageLua:find(token, 1, true)
    if startAt then
      local root = pageLua:sub(1, startAt - 1)
      return root .. relative
    end
  end

  local indexRel = "App/" .. book .. "/index.lua"
  local indexLua = system.pathForFile(indexRel, system.ResourceDirectory)
  if indexLua then
    local token = indexRel
    local startAt = indexLua:find(token, 1, true)
    if startAt then
      local root = indexLua:sub(1, startAt - 1)
      return root .. relative
    end
  end

  local resourceRoot = system.pathForFile("", system.ResourceDirectory)
  if resourceRoot then
    return resourceRoot .. relative
  end

  return relative
end

local function loadLayout(path)
  local fullPath = system.pathForFile(path, system.ResourceDirectory)
  if not fullPath then
    return nil
  end

  local file = io.open(fullPath, "r")
  if not file then
    return nil
  end

  local contents = file:read("*a")
  io.close(file)

  if not contents or contents == "" then
    return nil
  end

  return json.decode(contents)
end

local instance = require("commands.kwik.baseCommand").new(
  function(params)
    local UI = params.UI
    local book = UI and UI.editor and UI.editor.currentBook or nil
    local page = UI and UI.page or nil

    if not book or not page then
      native.showAlert("alert", "Unable to resolve current book/page")
      return
    end

    local layoutPath = "App/" .. book .. "/assets/images/" .. page .. "/layout.json"
    local layout = loadLayout(layoutPath)
    if not layout then
      local savePath = resolveSavePath(book, page)
      local command = "cd webEditor\nnode  src/server.js --save-path " .. tostring(savePath)
      native.showAlert("layout.json not found", "Could not find " .. layoutPath .. "\n\nUse webEditor command:\n" .. command)
      return
    end

    native.showAlert(
      "confirm",
      "do you like to load layout.json in images/" .. page .. "?",
      {"Yes", "No"},
      function(event)
        if event and event.action == "clicked" and event.index == 1 then
          scripts.createFromLayout(book, page, layout)
        end
      end
    )
  end
)

return instance
