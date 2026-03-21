local current = ...
local parent, root = newModule(current)
local util = require(kwikGlobal.ROOT.."editor.util")
local json = require("json")

local M = {}

-- -------------------------------------------------------------------------
-- Private: App Support cache file paths
-- -------------------------------------------------------------------------
local function _mtimeCachePath(book)
  return system.pathForFile("kwik_asset_mtimes_"..book..".json", system.ApplicationSupportDirectory)
end

local function _assetsCachePath(book)
  return system.pathForFile("kwik_assets_"..book..".json", system.ApplicationSupportDirectory)
end

local function _loadJsonFile(path)
  if not path then return nil end
  local file = io.open(path, "r")
  if not file then return nil end
  local s = file:read("*a")
  file:close()
  local ok, t = pcall(json.decode, s)
  return ok and t or nil
end

local function _saveJsonFile(path, data)
  if not path then return false end
  local file = io.open(path, "w")
  if not file then return false end
  file:write(json.encode(data))
  file:close()
  return true
end

local function _snapshotFolderMtimes(assetsPath)
  local snapshot = {}
  for entry in lfs.dir(assetsPath) do
    if entry ~= "." and entry ~= ".." then
      local attr = lfs.attributes(assetsPath.."/"..entry)
      if attr and attr.mode == "directory" then
        snapshot[entry] = attr.modification
      end
    end
  end
  return snapshot
end

local function _mtimesChanged(current, saved)
  if not saved then return true end
  for k, v in pairs(current) do
    if saved[k] ~= v then return true end
  end
  for k in pairs(saved) do
    if current[k] == nil then return true end
  end
  return false
end

-- -------------------------------------------------------------------------
-- Private: per-folder file scanners (called by M.scanAssetFolders)
-- -------------------------------------------------------------------------
local function readAsset(path, folder, map, parent, videoDir)
  -- print(path.."/"..folder)
  local entries = {}
  local success = lfs.chdir( path.."/"..folder )
  if success then
    for file in lfs.dir( path.."/"..folder ) do
      if util.isDir(file) and file~="." and file~=".."  then
        -- print("", "@Found dir " .. file )
        local children = readAsset(path.."/"..folder, file, map, folder, videoDir)
        for i=1, #children do
          entries[#entries + 1] = children[i]
        end
      elseif file~="." and file~=".."  and file:find(".lua")  ==  nil and file:find("@") == nil and file:find(".json")  ==  nil
        and file:sub(1, 1) ~="." then
        local mapEntry = map[file]
        if mapEntry == nil then
          local v
          if parent==nil then
            v = folder
          else
            v = parent.."/"..folder
          end
          -- Strip videoDir from path if present
          if videoDir and v:find("^"..videoDir.."/") then
            v = v:sub(#videoDir + 2)
          elseif videoDir and v == videoDir then
            v = ""
          end
          entries[#entries + 1] = {name=file, path=v, links={}}
        else
          mapEntry.isExist = true
          -- Update path based on actual file location, not the old path from map
          local v
          if parent==nil then
            v = folder
          else
            v = parent.."/"..folder
          end
          -- Strip videoDir from path if present
          if videoDir and v:find("^"..videoDir.."/") then
            v = v:sub(#videoDir + 2)
          elseif videoDir and v == videoDir then
            v = ""
          end
          entries[#entries + 1] = {name=mapEntry.name, path=v, links=mapEntry.links}
        end
      end
    end
    lfs.chdir( path )
  end
  return entries
end

local function readAssetAudio(path, folder, map, parent, videoDir)
  -- print(path.."/"..folder)
  local entries = {}
  local success = lfs.chdir( path.."/"..folder )
  if success then
    for file in lfs.dir( path.."/"..folder ) do
      if util.isDir(file) and file~="." and file~=".."  then
        -- print("", "@Found dir " .. file )
        local children = readAssetAudio(path.."/"..folder, file, map, folder, videoDir)
        for i=1, #children do
          entries[#entries + 1] = children[i]
        end
      elseif file~="." and file~=".."  and file:find(".lua")  ==  nil and file:find("@") == nil and file:find(".json")  ==  nil
        and file:sub(1, 1) ~="." then
        local mapEntry = map[file]
        if mapEntry == nil then
          local v
          if parent==nil then
            v = folder
          else
            v = parent.."/"..folder
          end
          -- Strip videoDir from path if present
          if videoDir and v:find("^"..videoDir.."/") then
            v = v:sub(#videoDir + 2)
          elseif videoDir and v == videoDir then
            v = ""
          end
          entries[#entries + 1] = {name=file, path=v:gsub("audios/",""), links={}}
        else
          mapEntry.isExist = true
          -- Update path based on actual file location, not the old path from map
          local v
          if parent==nil then
            v = folder
          else
            v = parent.."/"..folder
          end
          -- Strip videoDir from path if present
          if videoDir and v:find("^"..videoDir.."/") then
            v = v:sub(#videoDir + 2)
          elseif videoDir and v == videoDir then
            v = ""
          end
          entries[#entries + 1] = {name=mapEntry.name, path=v:gsub("audios/",""), links=mapEntry.links}
        end
      end
    end
    lfs.chdir( path )
  end
  return entries
end

local function readAssetParticles(path, folder, map, parent, videoDir)
  -- print(path.."/"..folder)
  local entries = {}
  local success = lfs.chdir( path.."/"..folder )
  if success then
    for file in lfs.dir( path.."/"..folder ) do
      if util.isDir(file) and file~="." and file~=".."  then
        -- print("", "@Found dir " .. file )
        local children = readAssetParticles(path.."/"..folder, file, map, folder, videoDir)
        for i=1, #children do
          entries[#entries + 1] = children[i]
        end
      elseif file~="." and file~=".."  and file:find(".lua") or file:find(".json") and file:sub(1, 1) ~="." then
        local mapEntry = map[file]
        if mapEntry == nil then
          local v
          if parent==nil then
            v = folder
          else
            v = parent.."/"..folder
          end
          -- Strip videoDir from path if present
          if videoDir and v:find("^"..videoDir.."/") then
            v = v:sub(#videoDir + 2)
          elseif videoDir and v == videoDir then
            v = ""
          end
          entries[#entries + 1] = {name=file, path=v:gsub("particles/",""), links={}}
        else
          mapEntry.isExist = true
          -- Update path based on actual file location, not the old path from map
          local v
          if parent==nil then
            v = folder
          else
            v = parent.."/"..folder
          end
          -- Strip videoDir from path if present
          if videoDir and v:find("^"..videoDir.."/") then
            v = v:sub(#videoDir + 2)
          elseif videoDir and v == videoDir then
            v = ""
          end
          entries[#entries + 1] = {name=mapEntry.name, path=v:gsub("particles/",""), links=mapEntry.links}
        end
      end
    end
    lfs.chdir( path )
  end
  return entries
end

-- -------------------------------------------------------------------------
-- Public API
-- -------------------------------------------------------------------------

-- Resolve the relative videoDir prefix from UI props.
-- e.g. "App/replacement/assets/videos/" -> "videos"
function M.resolveVideoDir(book, UI)
  local videoDir = UI and UI.props and UI.props.videoDir or ""
  if videoDir ~= "" then
    videoDir = videoDir:gsub("^App/" .. book .. "/assets/", "")
    if videoDir:sub(-1) == "/" then
      videoDir = videoDir:sub(1, -2)
    end
  end
  return videoDir
end

-- Return cached (assets, map) on cache hit, or (nil, currentMtimes) on miss.
function M.loadCachedAssets(book, assetsRootPath)
  local ok = pcall(lfs.chdir, assetsRootPath)
  if not ok then return nil end
  local currentMtimes = _snapshotFolderMtimes(assetsRootPath)
  local savedMtimes   = _loadJsonFile(_mtimeCachePath(book))
  if _mtimesChanged(currentMtimes, savedMtimes) then
    return nil, currentMtimes  -- hand back snapshot so caller can save it later
  end
  local cachedAssets = _loadJsonFile(_assetsCachePath(book))
  if not cachedAssets then return nil, currentMtimes end
  -- print("[AssetEditor] Folder mtimes unchanged, using cached assets for: "..book)
  local map = {}
  for _, entries in pairs(cachedAssets) do
    if type(entries) == "table" then
      for i, entry in next, entries do
        if type(entry) == "table" and entry.name then
          entry.index = i
          map[entry.name] = entry
        end
      end
    end
  end
  return cachedAssets, map
end

-- Load or create the default asset model for a book.
function M.loadAssetModel(book, _model)
  if _model then return _model end
  local modelPath = "App." .. book .. ".assets.model"
  local success, loadedModel = pcall(require, modelPath)
  if success then
    print("found:", modelPath)
    return loadedModel
  end
  -- Default empty model
  local model = { audios={}, sprites={}, videos={}, particles={}, images={}, www={} }
  -- Try to persist it so future requires succeed.
  local assetsPath = system.pathForFile("App/" .. book .. "/assets", system.ResourceDirectory)
  if assetsPath then
    pcall(lfs.mkdir, assetsPath)
    local modelFilePath = system.pathForFile("App/" .. book .. "/assets/model.lua", system.ResourceDirectory)
    if modelFilePath then
      local file = io.open(modelFilePath, "w")
      if file then
        file:write("local M = {\n  audios={}, sprites={}, videos={},\n  particles={}, images={}, www={}\n}\nreturn M\n")
        file:close()
        print("[Asset Editor] Created default model.lua for book: " .. book)
      end
    end
  end
  return model
end

-- Build the name→entry lookup map from a loaded model.
function M.buildMap(model)
  local map = {}
  for k, v in pairs(model) do
    for i, entry in next, v do
      entry.index = i
      map[entry.name] = entry
    end
  end
  return map
end

-- Scan all asset subfolders and populate the assets table.
function M.scanAssetFolders(book, map, videoDir)
  local assets = { audios={} }
  local path = system.pathForFile("App/"..book.."/assets", system.ResourceDirectory)
  local success = lfs.chdir(path)
  if success then
    for folder in lfs.dir(path) do
      if util.isDir(folder) and folder ~= "." and folder ~= ".." then
        print("Reading asset files in " .. folder)
        if folder == "particles" then
          assets[folder] = readAssetParticles(path, folder, map, nil, videoDir)
        elseif folder == "audios" then
          assets[folder] = readAssetAudio(path, folder, map, nil, videoDir)
        else
          assets[folder] = readAsset(path, folder, map, nil, videoDir)
        end
      end
    end
  end
  return assets
end

-- Split the flat audios list into short/long audios and sync audios.
function M.splitAudios(assets)
  local audios, syncs = {}, {}
  for _, entry in next, assets.audios do
    if entry.path:find("sync") then
      syncs[#syncs+1] = entry
    else
      audios[#audios+1] = entry
    end
  end
  assets.audios = audios
  assets.syncs  = syncs
end

-- Persist the fresh mtime snapshot and scanned assets to App Support.
function M.saveAssetCache(book, assetsRootPath, currentMtimes, assets)
  if not assetsRootPath then return end
  if not currentMtimes then
    local ok = pcall(lfs.chdir, assetsRootPath)
    if ok then currentMtimes = _snapshotFolderMtimes(assetsRootPath) end
  end
  if currentMtimes then
    _saveJsonFile(_mtimeCachePath(book), currentMtimes)
    _saveJsonFile(_assetsCachePath(book), assets)
  end
end

return M
