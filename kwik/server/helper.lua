local M = {}

local json = require("json")
local lfs = require("lfs")

local B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'

function M.getCurrentBookAndPage(harness)
  local UI = harness and harness.UI or {}
  local editor = UI and UI.editor or {}
  local book = (editor and editor.currentBook) or UI.book or "book1"
  local page = (editor and editor.currentPage) or UI.page or "page1"
  return book, page
end

function M.getFixedSavePaths(harness)
  local book, page = M.getCurrentBookAndPage(harness)
  local saveRel = "App/" .. book .. "/assets/images/" .. page
  local rootPath = system.pathForFile("", system.ResourceDirectory) or ""
  rootPath = rootPath:gsub("/+$", "")
  local saveAbs = rootPath .. "/" .. saveRel
  local layoutPath = saveAbs .. "/layout.json"
  return saveRel, saveAbs, layoutPath
end

function M.readAllText(path)
  local fh = io.open(path, "r")
  if not fh then
    return nil
  end
  local content = fh:read("*a")
  fh:close()
  return content
end

function M.decodeBase64(data)
  if type(data) ~= "string" then
    return nil
  end
  data = data:gsub("[^" .. B64 .. "=]", "")
  local bits = data:gsub(".", function(x)
    if x == "=" then
      return ""
    end
    local r, f = "", (B64:find(x, 1, true) or 1) - 1
    for i = 6, 1, -1 do
      r = r .. ((f % 2 ^ i - f % 2 ^ (i - 1) > 0) and "1" or "0")
    end
    return r
  end)
  local out = bits:gsub("%d%d%d?%d?%d?%d?%d?%d?", function(x)
    if #x ~= 8 then
      return ""
    end
    local c = 0
    for i = 1, 8 do
      if x:sub(i, i) == "1" then
        c = c + 2 ^ (8 - i)
      end
    end
    return string.char(c)
  end)
  return out
end

function M.ensureDirRecursive(path)
  if type(path) ~= "string" or path == "" then
    return
  end
  local current = path:sub(1, 1) == "/" and "/" or ""
  for part in path:gmatch("[^/]+") do
    if current == "" then
      current = part
    elseif current == "/" then
      current = current .. part
    else
      current = current .. "/" .. part
    end
    if lfs.attributes(current, "mode") ~= "directory" then
      lfs.mkdir(current)
    end
  end
end

function M.getFileName(pathOrName)
  local raw = tostring(pathOrName or "")
  local name = raw:match("([^/\\]+)$")
  return name or raw
end

function M.toBaseName(img)
  local raw = M.getFileName((img and (img.originalPath or img.path)) or ("image_" .. tostring((img and img.id) or "x")))
  local stripped = raw:gsub("@(?:4x|2x)(%.[^%.]+)$", "%1")
  if stripped == "" then
    return raw
  end
  return stripped
end

function M.makeUniqueBaseName(baseName, used)
  local name = tostring(baseName or "")
  if name == "" then
    name = "image.png"
  end

  if not used[name] then
    used[name] = true
    return name
  end

  local stem, ext = name:match("^(.*)(%.[^%.]+)$")
  if not stem then
    stem, ext = name, ""
  end

  local n = 2
  while true do
    local candidate = stem .. "_" .. tostring(n) .. ext
    if not used[candidate] then
      used[candidate] = true
      return candidate
    end
    n = n + 1
  end
end

function M.hasIncomingImageData(img)
  if type(img) ~= "table" then
    return false
  end
  if type(img.imageData) == "string" and img.imageData:find("^data:") ~= nil then
    return true
  end
  local keys = { "imageData4x", "imageData2x", "imageData1x" }
  for i = 1, #keys do
    local value = img[keys[i]]
    if type(value) == "string" and value:find("^data:") ~= nil then
      return true
    end
  end
  return false
end

function M.addSuffix(fileName, suffix)
  if not suffix or suffix == "" then
    return fileName
  end
  if fileName:find("%.[^%.]+$") then
    return fileName:gsub("(%.[^%.]+)$", suffix .. "%1")
  end
  return fileName .. suffix
end

function M.extractBase64(dataUri)
  if type(dataUri) ~= "string" then
    return nil
  end
  local direct = dataUri:match("^data:image/[%w%+%-%.]+;base64,(.*)$")
  if direct then
    return direct
  end
  local _, idx = dataUri:find(",", 1, true)
  if idx then
    return dataUri:sub(idx + 1)
  end
  return nil
end

function M.writeBinaryFile(path, content)
  local fh, err = io.open(path, "wb")
  if not fh then
    return false, err
  end
  fh:write(content)
  fh:close()
  return true
end

function M.writeDataUri(dataUri, path)
  local b64 = M.extractBase64(dataUri)
  if not b64 then
    return false, "Invalid data URI"
  end
  local decoded = M.decodeBase64(b64)
  if decoded == nil then
    return false, "Failed to decode base64"
  end
  return M.writeBinaryFile(path, decoded)
end

function M.parseRequestJson(data, request, parsers)
  if type(data) == "table" then
    return data
  end
  if type(data) ~= "string" then
    return nil
  end
  local contentType = ""
  if request and request._headers then
    contentType = request._headers["content-type"] or ""
  end
  if contentType:find("application/json", 1, true) then
    local ok, value = pcall(json.decode, data)
    if ok then
      return value
    end
  end
  if parsers then
    local shortType = contentType:match("application/([^;]+)")
    if shortType and parsers[shortType] then
      local ok, value = pcall(parsers[shortType], data)
      if ok then
        return value
      end
    end
  end
  return nil
end

function M.handleApiGet(request, args, harness)
  if args[2] == "health" then
    return json.encode({ status = "ok", api = "layout" })
  end

  if args[2] == "config" then
    local saveRel = M.getFixedSavePaths(harness)
    return json.encode({ fixedSavePath = true, savePath = saveRel })
  end

  if args[2] == "layout" then
    return json.encode({
      canvas = { width = 1920, height = 1280 },
      images = {},
      groups = {}
    })
  end

  if args[2] == "saved" then
    local _, _, layoutPath = M.getFixedSavePaths(harness)
    if #args == 2 then
      local stat = lfs.attributes(layoutPath)
      if stat and stat.mode == "file" then
        local createdAt = stat.modification and (stat.modification * 1000) or nil
        return json.encode({
          { name = "layout", downloadUrl = "/saved/layout.json", createdAt = createdAt }
        })
      end
      return "[]"
    end

    local text = M.readAllText(layoutPath)
    if text then
      return text
    end
    return json.encode({ error = "Not found" })
  end

  return nil
end

function M.handleApiLayoutPost(data, request, parsers, harness)
  local body = M.parseRequestJson(data, request, parsers)
  if type(body) ~= "table" then
    return json.encode({ success = false, error = "Invalid JSON body" })
  end

  local layout = body.layout or body
  if type(layout) ~= "table" then
    return json.encode({ success = false, error = "Layout payload is required" })
  end
  if type(layout.canvas) ~= "table" then
    return json.encode({ success = false, error = "Canvas is required" })
  end
  if type(layout.images) ~= "table" then
    return json.encode({ success = false, error = "Images array is required" })
  end

  local saveRel, saveAbs = M.getFixedSavePaths(harness)
  M.ensureDirRecursive(saveAbs)

  local variants = {
    { key = "imageData4x", suffix = "@4x", label = "@4x" },
    { key = "imageData2x", suffix = "@2x", label = "@2x" },
    { key = "imageData1x", suffix = nil, label = "base" },
  }

  local warnings = {}
  local occupiedBaseNames = {}

  for i = 1, #layout.images do
    local img = layout.images[i]
    if type(img) == "table" and not M.hasIncomingImageData(img) then
      local base = M.toBaseName(img)
      occupiedBaseNames[base] = true
    end
  end

  for i = 1, #layout.images do
    local img = layout.images[i]
    if type(img) == "table" then
      local base = M.toBaseName(img)
      local hasIncomingData = M.hasIncomingImageData(img)
      if hasIncomingData then
        local uniqueBase = M.makeUniqueBaseName(base, occupiedBaseNames)
        if uniqueBase ~= base then
          print("[layout-save] Renamed colliding image path", base, "->", uniqueBase)
        end
        base = uniqueBase
      else
        occupiedBaseNames[base] = true
      end
      img.path = base
      img.originalPath = base

      local hasLegacyBase = type(img.imageData) == "string" and img.imageData:find("^data:") ~= nil
      local missing = {}
      for _, variant in ipairs(variants) do
        local value = img[variant.key]
        local present = type(value) == "string" and value:find("^data:") ~= nil
        if variant.key == "imageData1x" and hasLegacyBase then
          present = true
        end
        if not present then
          missing[#missing + 1] = variant.label
        end
      end
      if hasIncomingData and #missing > 0 then
        local warning = { image = base, missing = missing }
        warnings[#warnings + 1] = warning
        print("[layout-save] Missing image variants", json.encode(warning))
      end

      for _, variant in ipairs(variants) do
        local value = img[variant.key]
        if type(value) == "string" and value:find("^data:") ~= nil then
          local fileName = M.addSuffix(base, variant.suffix)
          local filePath = saveAbs .. "/" .. fileName
          local ok, err = M.writeDataUri(value, filePath)
          if not ok then
            print("Failed to write", fileName, err)
          end
        end
        img[variant.key] = nil
      end

      if type(img.imageData) == "string" and img.imageData:find("^data:") ~= nil then
        local filePath = saveAbs .. "/" .. base
        local ok, err = M.writeDataUri(img.imageData, filePath)
        if not ok then
          print("Failed to write", base, err)
        end
      end
      img.imageData = nil
    end
  end

  local layoutPath = saveAbs .. "/layout.json"
  local fh, err = io.open(layoutPath, "w")
  if not fh then
    return json.encode({ success = false, error = "Failed to write layout.json: " .. tostring(err) })
  end
  fh:write(json.encode(layout))
  fh:close()

  local result = {
    success = true,
    layoutId = os.time(),
    layoutName = "layout",
    downloadUrl = "/saved/layout.json",
    warnings = warnings,
    savePath = saveRel,
  }
  return json.encode(result)
end

return M
