local name = ...
local parent, root = newModule(name)
--
local M = {}
local pegasus = require(parent.."pegasus.init")
local harness = require(parent.."harness")
local mimetypes = require(parent.."mimetypes")
local json = require("json")
local yaml = require(parent..'yaml')
--local util = require(kwikGlobal.ROOT.."editor.util")
--local nanostores = require("nanostores.index")

local doPost = require(parent.."doPost")
local doGet = require(parent.."doGet")
local doPut = require(parent.."doPut")
local doDelete = require(parent.."doDelete")
local helper = require(parent.."helper")

local app

local parsers = {
  lua = function(data)
    if data  then
      print(data)
      local f = loadstring(data)
      local status, arg = pcall(f)
      if status then
        return json.encode(arg) or "true"
      else
        local pos = arg:find("stack traceback")
        if pos then
          return arg:sub(1, pos-1)
        else
          return arg
        end
      end
      -- return loadstring('return '.. data)()
    end
	end,
	yaml = function(data)
		return yaml.eval(data)
	end,
	json = function(data)
		return json.decode(data)
	end
}

--
-- To ensure proper functionality, each layer and each nested layer (child of a layer group)
-- must have a unique name. Duplicate names may cause errors or unexpected behavior.
--
-- For doGet allows to use a layer' parent name. It only supports one parent level.
--  for instacnes,
--      /book/page/parent/layer
--
--  the syntax parent/parent/layer is not supported

--  GET /book/page/layer is a normal syntax, parent/layser is optional syntax for clarification to fetch the properteis of a layer
--
-- for class
--  GET /book/page/layer/class
--  GET /book/page/parent/layer/class
--
-- POST does not allow 'parent' because to create/modify a class, 'parent/layer' syntax conflicts with layer/class
-- each layer has a unique name, we can reference a layer for POST
--
--   POST /book/page/layer/class
--


local path = system.pathForFile(kwikGlobal.PATH.."/server/docs", system.ResouceDirectory)
local webEditorPath = system.pathForFile(kwikGlobal.PATH.."/server/webEditor", system.ResourceDirectory)
local server = pegasus:new({
	port='9090',
	location=path
})

local function readFile(path, mode)
  local fh = io.open(path, mode or "rb")
  if not fh then
    return nil
  end
  local content = fh:read("*a")
  fh:close()
  return content
end

local function serveFile(response, filePath)
  local content = readFile(filePath, "rb")
  if not content then
    return false
  end
  response:statusCode(200)
  response:contentType(mimetypes.guess(filePath) or "application/octet-stream")
  response:write(content)
  return true
end

local function tryServeCandidates(response, basePath, candidates)
  for i = 1, #candidates do
    local ok = serveFile(response, basePath .. "/" .. candidates[i])
    if ok then
      return true
    end
  end
  return false
end

local function serveWebEditor(request, response)
  if not webEditorPath then
    return false
  end

  if request._method ~= "GET" then
    return false
  end

  local reqPath = request._path or "/"

  local candidates = nil
  local isWebEditorAssetRequest = false
  if reqPath == "/webEditor" or reqPath == "/webEditor/" then
    candidates = {"index.html"}
    isWebEditorAssetRequest = true
  elseif reqPath:find("^/webEditor/", 1, false) then
    local rel = reqPath:gsub("^/webEditor/", "")
    if rel == "" then
      rel = "index.html"
    end
    candidates = {rel}
    isWebEditorAssetRequest = true
  elseif reqPath:find("^/static/", 1, false) then
    local rel = reqPath:gsub("^/static/", "")
    candidates = {rel, "react/" .. rel}
    isWebEditorAssetRequest = true
  elseif reqPath == "/app.js" or reqPath == "/style.css" then
    local rel = reqPath:sub(2)
    candidates = {rel, "react/" .. rel}
    isWebEditorAssetRequest = true
  elseif reqPath:find("^/assets/", 1, false) then
    local rel = reqPath:sub(2)
    candidates = {rel, "react/" .. rel}
    isWebEditorAssetRequest = true
  elseif reqPath == "/favicon.svg" or reqPath == "/icons.svg" then
    local rel = reqPath:sub(2)
    candidates = {rel, "react/" .. rel}
    isWebEditorAssetRequest = true
  end

  if not candidates then
    return false
  end

  for i = 1, #candidates do
    if candidates[i]:find("%.%.", 1, true) then
      response:statusCode(400)
      response:contentType("text/plain")
      response:write("Bad request")
      return true
    end
  end

  if tryServeCandidates(response, webEditorPath, candidates) then
    return true
  end

  if isWebEditorAssetRequest then
    response:statusCode(404)
    response:contentType("text/plain")
    response:write("Not found")
    return true
  end

  return false
end

local function urlDecode(value)
  if type(value) ~= "string" then
    return ""
  end
  return value:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)
end

local function isImageRequestPath(path)
  if type(path) ~= "string" then
    return false
  end
  local lower = path:lower()
  return lower:match("%.png$") ~= nil
    or lower:match("%.jpe?g$") ~= nil
    or lower:match("%.webp$") ~= nil
end

local function normalizeRelativePath(path)
  if type(path) ~= "string" then
    return nil
  end
  local rel = urlDecode(path)
  rel = rel:gsub("^/+", "")
  if rel == "" then
    return nil
  end
  if rel:find("..", 1, true) then
    return nil
  end
  return rel
end

-- GET /api/screenshot (or /screenshot) -> a PNG of the current Simulator screen.
--
-- The OS-level `screencapture` needs Screen Recording permission and a window id,
-- which a build script usually cannot get; the Simulator can always save its own
-- screen, so the capture happens here and the bytes go straight back. This is
-- what `kwik screenshot` fetches.
local function serveScreenshot(request, response)
  if request._method ~= "GET" then
    return false
  end
  local reqPath = (request._path or ""):gsub("/+$", "")
  if reqPath ~= "/api/screenshot" and reqPath ~= "/screenshot" then
    return false
  end

  local filename = "kwik-screenshot.png"
  local ok, err = pcall(function()
    local snapshot = display.captureScreen(false)
    if snapshot == nil then
      error("display.captureScreen returned nil")
    end
    display.save(snapshot, { filename = filename, baseDir = system.TemporaryDirectory })
    snapshot:removeSelf()
  end)
  if not ok then
    response:statusCode(500)
    response:contentType("text/plain")
    response:write("screenshot failed: " .. tostring(err))
    return true
  end

  local path = system.pathForFile(filename, system.TemporaryDirectory)
  local bytes = path and readFile(path, "rb")
  if path then
    os.remove(path)
  end
  if not bytes then
    response:statusCode(500)
    response:contentType("text/plain")
    response:write("screenshot was not written")
    return true
  end

  response:statusCode(200)
  response:contentType("image/png")
  response:write(bytes)
  return true
end

local function serveSavedImage(request, response)
  if request._method ~= "GET" then
    return false
  end

  local reqPath = request._path or "/"
  if not isImageRequestPath(reqPath) then
    return false
  end

  local relativePath = reqPath
  if reqPath:find("^/saved/", 1, false) then
    relativePath = reqPath:gsub("^/saved/", "")
  elseif reqPath:sub(1, 1) == "/" then
    relativePath = reqPath:sub(2)
  end

  relativePath = normalizeRelativePath(relativePath)
  if not relativePath then
    response:statusCode(400)
    response:contentType("text/plain")
    response:write("Bad request")
    return true
  end

  local _, saveAbs = helper.getFixedSavePaths(harness)
  local filePath = saveAbs .. "/" .. relativePath
  if serveFile(response, filePath) then
    return true
  end

  response:statusCode(404)
  response:contentType("text/plain")
  response:write("Not found")
  return true
end

function M.run (params)
  -- harness:init("../../../sample-projects", params)
  if not M.isRunning then
    harness:init("App", params)
    --
    server:start(function (request, response)
      print "It's running..."
      print(request._method, request._path)

      if serveWebEditor(request, response) then
        return
      end

      if serveScreenshot(request, response) then
        return
      end

      if serveSavedImage(request, response) then
        return
      end

      local ret, error = nil
      if request._method == "POST" then
        if request._path == "/hprint" then
          local data = request:post()
          if type(data) == "string" then
            local _type = request._headers["content-type"]:sub(string.len("application/") + 1)
            ret = parsers[_type](data)
            print(ret)
          end
        else
          ret = doPost:process(request, parsers, response)
        end
      elseif request._method == "GET" then
        ret = doGet:process(request)
      elseif request._method == "PUT" then
        ret = doPut:process(request, parsers)
      elseif request._method == "DELETE" then
        ret = doDelete:process(request)
      end
      if response._deferred then
        return
      end
      if ret == nil then
        -- response:write("Done"..request._path)
        response:write("null")
      else
        response:write(ret)
      end
    end)
  end
  M.isRunning = true
end

return M
