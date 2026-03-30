local name = ...
local parent, root = newModule(name)

local scripts = require(kwikGlobal.ROOT.."editor.scripts.commands")
local jsonSelector = require(kwikGlobal.ROOT.."editor.picker.jsonSelector")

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


local instance = require("commands.kwik.baseCommand").new(
  function(params)
    local UI = params.UI
    local book = UI and UI.editor and UI.editor.currentBook or nil
    local page = UI and UI.page or nil

    if not book or not page then
      native.showAlert("alert", "Unable to resolve current book/page")
      return
    end

    local folderPath = resolveSavePath(book, page)
    local jsonFiles = jsonSelector.listJsonFiles(folderPath)

    if #jsonFiles == 0 then
      native.showAlert("No JSON files", "Could not find any JSON files in\n" .. folderPath)
      return
    end

    jsonSelector.showSelector(UI, jsonFiles, function(selectedFiles)
      local merged, loadedCount = jsonSelector.mergeLayouts(folderPath, selectedFiles)
      if loadedCount == 0 then
        native.showAlert("Import failed", "Could not decode selected JSON file(s).")
        return
      end
      scripts.createFromLayout(book, page, merged)
    end)
  end
)

return instance
