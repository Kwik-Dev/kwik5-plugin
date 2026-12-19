local M = {}
local filename = "assets.json"
local onDownloadComplete
local onDownloadError
local assetsTableLocal = {}

local zip = require("plugin.zip")
local json = require("json")
local lfs = require("lfs")
local queue = require(kwikGlobal.ROOT.."lib.queue")

local spinner = require(kwikGlobal.ROOT.."components.bookstore.view.spinner").new("download server")

local model = nil
local URL = nil
-- [<book><version>] = last HTTP status the manifest fetch for that book got, if it failed.
local manifestErrors = {}
--
-- Per-book source and credentials (issue #61).
--
-- A book may live at its own bookshop (`book.url`) and may need credentials to read it
-- (`book.headers`, or `book.auth(book)` when the token has to be minted per fetch). Nothing
-- below may build a URL or a request by hand: one base, one header table, so the ungated
-- `model.URL` case and the gated one take exactly the same path.
--
local AUTH_RETRIES = 1

-- book name -> model entry. Callers pass strings at every step (queue items, file names), and
-- only the model knows how that book is served.
local function bookFor(nameOrBook)
  if type(nameOrBook) == "table" then
    return nameOrBook
  end
  if model and model.books then
    return model.books[nameOrBook]
  end
  return nil
end

-- `<book.url or model.URL>`. The manifest, the page zips and the online thumbnail all sit at
-- the same base, so an override moves all three or none of them.
local function bookBase(nameOrBook)
  local book = bookFor(nameOrBook)
  return (book and book.url) or URL
end

-- Headers for one fetch. `auth` runs first because it is the one that can mint a short-lived
-- token; `headers` is the static fallback and loses key by key, because a static value cannot
-- expire and so cannot be the fresher one. Returns nil for a plain GET.
local function bookHeaders(nameOrBook)
  local book = bookFor(nameOrBook)
  if not book then
    return nil
  end
  local headers
  if type(book.headers) == "table" then
    headers = {}
    for k, v in pairs(book.headers) do
      headers[k] = v
    end
  end
  if type(book.auth) == "function" then
    local ok, provided = pcall(book.auth, book)
    if not ok then
      print("bookstore: book.auth failed for " .. tostring(book.name) .. ":", provided)
    elseif type(provided) == "table" then
      headers = headers or {}
      for k, v in pairs(provided) do
        headers[k] = v
      end
    elseif provided ~= nil then
      print("bookstore: book.auth must return a table of headers or nil, got " .. type(provided))
    end
  end
  return headers
end

-- The one line a dialog can show for a book that could not be fetched.
local function failureMessage(nameOrBook, status)
  local base = (model and model.downloadErrorMessage) or "Check network alive to download the content"
  local book = bookFor(nameOrBook)
  local name = (book and book.name) or tostring(nameOrBook)
  if status == 401 or status == 403 then
    return base .. " (" .. name .. ": authorization failed, HTTP " .. status .. ")"
  elseif status and status ~= 0 then
    return base .. " (" .. name .. ": HTTP " .. status .. ")"
  end
  return base
end

-- One GET, with the credentials composed at call time so that a retry gets a fresh auth().
-- options: book, filename, baseDir, params, onEnded(event), onFailed(event, status)
local function request(url, options)
  local attempt = 0
  local function fire()
    attempt = attempt + 1
    local params = {}
    for k, v in pairs(options.params or {}) do
      params[k] = v
    end
    local headers = bookHeaders(options.book)
    if headers and next(headers) then
      params.headers = headers
    end
    network.download(
      url,
      "GET",
      function(event)
        if event.isError then
          print("bookstore: network error:", url)
          options.onFailed(event, nil)
          return
        end
        if event.phase ~= "ended" then
          return
        end
        local status = event.status or 0
        if math.floor(status / 100) <= 3 then
          options.onEnded(event)
          return
        end
        -- 403 is how a server says "that token has expired": call auth() again and retry once,
        -- because an expired token is the common case, not an error. 401 means nothing usable
        -- was sent at all — the same request would be refused the same way, so no retry.
        -- Both end up as a failure this book reports; neither is allowed to look like success.
        local book = bookFor(options.book)
        if status == 403 and attempt <= AUTH_RETRIES and type(book) == "table" and type(book.auth) == "function" then
          print("bookstore: HTTP 403 from " .. url .. " - retrying once with a fresh auth()")
          fire()
        else
          options.onFailed(event, status)
        end
      end,
      params,
      options.filename,
      options.baseDir
    )
  end
  fire()
end

function isDir(name)
  if type(name) ~= "string" then
    return false
  end
  local cd = lfs.currentdir()
  if cd == nil then return false end
  local is = lfs.chdir(name) and true or false
  lfs.chdir(cd)
  return is
end

function isFile(name)
  if type(name) ~= "string" then
    return false
  end
  if not isDir(name) then
    return os.rename(name, name) and true or false
  -- note that the short evaluation is to
  -- return false instead of a possible nil
  end
  return false
end

function isFileOrDir(name)
  if type(name) ~= "string" then
    return false
  end
  return os.rename(name, name) and true or false
end

local jsonFile = function(filename, baseDir)
  local path = system.pathForFile(filename, baseDir)
  local contents
  local file = io.open(path, "r")
  if file then
    contents = file:read("*a")
    io.close(file)
    file = nil
  end
  return contents
end

local function fetchAssetJson(aQueue)
  local item = aQueue:poll()
  if item then
    local deferred = Deferred()
    local selectedBook = item.name
    local version = item.version or ""
    local key = selectedBook .. version
    --
    local url = bookBase(selectedBook) .. selectedBook .. version .. "/" .. filename
    print("fetchAssetJson", selectedBook, version)
    print("---------------------")
    print(url)
    print("---------------------")
    request(url .. "?a=" .. os.time(), {
      book = selectedBook,
      filename = key .. ".json",
      baseDir = system.TemporaryDirectory,
      params = { progress = true },
      onEnded = function(event)
        local options = {
          jsonFile = event.response.filename,
          jsonBaseDir = event.response.baseDirectory
        }
        M.saveDownloadablesAsJson(options, selectedBook, version)
        manifestErrors[key] = nil
        deferred:resolve()
      end,
      onFailed = function(event, status)
        -- Remembered per book: a manifest we could not fetch must fail that book at download
        -- time, not read as "nothing to download" (which would record it as saved, empty).
        manifestErrors[key] = status or 0
        print("error in fetchAssets", selectedBook, version, status)
        deferred:reject(status)
      end
    })
    return deferred:promise()
  else
    return nil
  end
end

local function fetchAssets()
  local aQueue = queue.new()
  -- also load bookName..version.."_assets.json" to assetsTableLocal[page]
  for k, v in pairs(model.books) do
    print(k, v)
    if #v.versions > 0 then
      for i = 1, #v.versions do
        local _version = v.versions[i]
        aQueue:offer({name = v.name, version = _version})
        local path = system.pathForFile(v.name .. _version .. "_assets.json", system.ApplicationSupportDirectory)
        if isFile(path) then
          assetsTableLocal[v.name .. _version] =
            json.decode(jsonFile(v.name .. _version .. "_assets.json", system.ApplicationSupportDirectory))
        else
          assetsTableLocal[v.name .. _version] = {}
        end
      end
    else
      aQueue:offer({name = v.name, version = ""})
      local path = system.pathForFile(v.name .. "_assets.json", system.ApplicationSupportDirectory)
      if isFile(path) then
        assetsTableLocal[v.name] = json.decode(jsonFile(v.name .. "_assets.json", system.ApplicationSupportDirectory))
      else
        assetsTableLocal[v.name] = {}
      end
    end
  end
  -- One book's failure must not stop the queue: a mixed set (a public book and a gated one)
  -- has to keep going, or a 403 on bookOne would leave bookFree without a manifest at all.
  local function pump()
    local promise = fetchAssetJson(aQueue)
    if promise == nil then
      print("fetchAssets is finished")
    else
      promise:always(pump)
    end
  end
  pump()
end

function M.startDownload(selectedBook, version)
  local deferred = Deferred()
  local _version = version or ""
  print("------ startDownload -------")
  -- A manifest that failed to load means the book is unreachable, not up to date: resolving
  -- here would call setFlagDownloaded() and record an empty book as saved. Fail instead, and
  -- report it a tick later — the failure belongs to NetworkMap.Downloading, which the
  -- transition that called us has not pushed yet.
  local manifestStatus = manifestErrors[selectedBook .. _version]
  if manifestStatus then
    local message = failureMessage(selectedBook, manifestStatus)
    print("bookstore: cannot download", selectedBook, _version, "-", message)
    timer.performWithDelay(
      10,
      function()
        if onDownloadError then
          onDownloadError(selectedBook, message)
        end
        deferred:reject(message)
      end
    )
    return deferred:promise()
  end
  local downloadables = M.getDownloadables(selectedBook, version)
  --local assetsRemote = json.decode(jsonFile("downloadable_"..selectedBook.._version..".json", system.TemporaryDirectory))
  print("downloadable_" .. selectedBook .. _version .. ".json", #downloadables)
  if #downloadables > 0 then
    local aQueue = queue.new()
    print("startDownload #downlodables", #downloadables)
    local size = 0
    for i = 1, #downloadables do
      print(downloadables[i].size)
      aQueue:offer(downloadables[i])
      size = size + downloadables[i].size
    end
    spinner:show()
    spinner.startTime = os.time()
    spinner.numOfDownloadables = #downloadables
    spinner.book = selectedBook .. " " .. _version
    spinner.bookSize = math.floor(size / (1024 * 1024))
    spinner.size = 0
    M.processDownload(aQueue, deferred, selectedBook, version)
  else
    timer.performWithDelay(
      10,
      function()
        deferred:resolve()
      end
    )
  end
  return deferred:promise()
end

function updatedAssetsTable(item, bookName, version)
  print("updateAssetsTable", filename, bookName, version)
  local asset = item.asset -- filename:sub(bookName:len()+1, filename:find("_")-1)
  local page = item.page -- filename:sub(filename:find("_") + 1, filename:find(".zip")-1)
  print("--- updateAssetsTable ---", asset, page)

  local _version = version or ""

  if assetsTableLocal[bookName .. _version][asset] == nil then
    assetsTableLocal[bookName .. _version][asset] = {}
  end

  if assetsTableLocal[bookName .. _version][asset][page] == nil then
    assetsTableLocal[bookName .. _version][asset][page] = {}
  end

  assetsTableLocal[bookName .. _version][asset][page].date = item.date
  -- The record mirrors the server manifest, whose entries are { date, size } — that is the
  -- shape saveDownloadablesAsJson/getDownloadables read back. Writing only `date` left it half
  -- written, which is what the samples patch at runtime: bookstoreStatus.reconcile fills the
  -- missing sizes in from tmp/<book>.json. With `size` written here, that workaround has
  -- nothing left to repair.
  assetsTableLocal[bookName .. _version][asset][page].size = item.size
  ---
  local path = system.pathForFile(bookName .. _version .. "_assets.json", system.ApplicationSupportDirectory)
  local file = io.open(path, "w+")
  jsonString = json.encode(assetsTableLocal[bookName .. _version])
  contents = file:write(jsonString)
  io.close(file)
end

function isUpdated(book, asset, page, date)
  if assetsTableLocal[book][asset] and assetsTableLocal[book][asset][page] then
    return not (assetsTableLocal[book][asset][page].date == date)
  end
  return true
end

M.saveDownloadablesAsJson = function(options, name, version)
  print("saveDownloadablesAsJson")
  local _version = version or ""
  local downloadables = {}
  local data = json.decode(jsonFile(options.jsonFile, options.jsonBaseDir))
  for asset, pages in pairs(data) do
    print("", asset, #pages)
    for k = 1, #pages do
      for page, info in pairs(pages[k]) do
        if isUpdated(name .. _version, asset, page, info.date) then
          table.insert(downloadables, {asset = asset, page = page, size = info.size, date = info.date})
        end
      end
    end
  end
  local path = system.pathForFile("downloadable_" .. name .. _version .. ".json", system.TemporaryDirectory)
  local fh, reason = io.open(path, "w+")
  if fh then
    fh:write(json.encode(downloadables))
    io.close(fh)
  else
    print("error", reason)
  end
  return downloadables, assets
end

M.getDownloadables = function(name, version)
  local _version = version or ""
  local path = system.pathForFile("downloadable_" .. name .. _version .. ".json", system.TemporaryDirectory)
  print("getDownloadables", path)
  if isFile(path) then
    return json.decode(jsonFile("downloadable_" .. name .. _version .. ".json", system.TemporaryDirectory))
  else
    print("getDownloadables None")
    return {}
  end
end

local function setFlagDownloaded(book, version)
  local _ver = version or ""
  local path = system.pathForFile(model.books[book].name .. _ver, system.ApplicationSupportDirectory)
  -- io.open opens a file at path. returns nil if no file found
  local fh, reason = io.open(path .. "/copyright.txt", "w+")
  if fh then
    fh:write("downloaded\n")
    io.close(fh)
  else
    print("error", reason)
  end
end

M.processDownload = function(downloadables, deferred, selectedBook, version)
  local promise = M.downloadAsset(downloadables, selectedBook, version)
  if promise == nil then
    setFlagDownloaded(selectedBook, version)
    onDownloadComplete(selectedBook, version)
    deferred:resolve()
    spinner:remove()
  else
    promise:done(
      function(item)
        print(item.asset)
        spinner.size = spinner.size + math.floor(item.size / (1024 * 1024))
        spinner:updateText()
        updatedAssetsTable(item, selectedBook, version)
        M.processDownload(downloadables, deferred, selectedBook, version)
      end
    )
    promise:fail(
      function(error)
        -- `error` is the HTTP status of the failed fetch when we have one (a 403 that survived
        -- the retry, a 401), so the dialog can say what actually happened instead of only
        -- "check the network".
        onDownloadError(selectedBook, failureMessage(selectedBook, error))
        deferred:reject(error)
        spinner:remove()
        print("Download Finished", error)
      end
    )
    promise:always(
      function()
      end
    )
  end
end

-- Absolute-path helpers. `moveAsset` used to `lfs.chdir` into the book folder and then ask for
-- relative names, so `lfs.dir` looked in `<book>/<page>` (which the archive never creates) and
-- every `os.rename` targeted a directory nobody had made: the files stayed at the archive's
-- extraction root and `<book>/` kept only `copyright.txt`. These do not touch the process CWD.
local function joinPath(base, ...)
  local out = tostring(base):gsub("[/\\]+$", "")
  for i = 1, select("#", ...) do
    out = out .. "/" .. tostring((select(i, ...))):gsub("^[/\\]+", ""):gsub("[/\\]+$", "")
  end
  return out
end

local function isDirectory(path)
  return path ~= nil and lfs.attributes(path, "mode") == "directory"
end

local function removeTree(path)
  if not isDirectory(path) then
    return os.remove(path)
  end
  for entry in lfs.dir(path) do
    if entry ~= "." and entry ~= ".." then
      removeTree(joinPath(path, entry))
    end
  end
  return lfs.rmdir(path)
end

local function copyTree(src, dst)
  if not isDirectory(dst) then
    lfs.mkdir(dst)
  end
  for entry in lfs.dir(src) do
    if entry ~= "." and entry ~= ".." then
      local from, to = joinPath(src, entry), joinPath(dst, entry)
      if isDirectory(from) then
        copyTree(from, to)
      else
        local input = io.open(from, "rb")
        if input then
          local data = input:read("*a")
          input:close()
          local output = io.open(to, "wb")
          if output then
            output:write(data)
            output:close()
          else
            print("moveAsset: cannot write " .. tostring(to))
          end
        else
          print("moveAsset: cannot read " .. tostring(from))
        end
      end
    end
  end
end

-- The archive is rooted at `<page>/` and `zip.uncompress` drops it at the Application Support
-- root, so the whole folder is what moves: `Application Support/<book><version>/<page>/` is the
-- layout the readers expect (`hasDownloaded` looks for `<book>/copyright.txt`, the pages sit
-- beside it). `os.rename` of the directory is one call; it is allowed to fail over to a copy
-- because Windows refuses renames across volumes.
local function moveAsset(bookProject, version, item)
  local bookDirName = bookProject .. (version or "")
  local appSupport = system.pathForFile("", system.ApplicationSupportDirectory)
  local srcDir = joinPath(appSupport, item.page)
  local bookDir = joinPath(appSupport, bookDirName)
  local dstDir = joinPath(bookDir, item.page)
  print("moveAsset", item.page, "->", bookDirName .. "/" .. item.page)

  if not isDirectory(srcDir) then
    print("moveAsset: nothing unpacked for " .. tostring(item.page) .. " at " .. srcDir)
    return
  end
  if not isDirectory(bookDir) then
    lfs.mkdir(bookDir)
  end
  if isDirectory(dstDir) then
    removeTree(dstDir) -- a re-download replaces the page wholesale
  end
  if not os.rename(srcDir, dstDir) then
    copyTree(srcDir, dstDir)
    removeTree(srcDir)
  end
  print("moveAsset: " .. tostring(item.page) .. " now at " .. dstDir)
end

local function uncompressZip(filename, baseDir, bookProj, version, item, deferred)
  print("uncompressZip", filename, baseDir)
  local options = {
    zipFile = filename,
    zipBaseDir = baseDir,
    dstBaseDir = system.ApplicationSupportDirectory,
    listener = function(event)
      if (event.isError) then
        print("Unzip error")
        deferred:reject()
        spinner:remove()
      else
        print("event.name:" .. event.name)
        print("event.type:" .. event.type)
        if (event.response and type(event.response) == "table") then
          -- for i = 1, #event.response do
          --     print( event.response[i] )
          -- end
          -- local selectedBook = event.response[1]
          -- selectedBook = selectedBook:sub(1, selectedBook:len()-1)
          print("zipListener:" .. filename)
          moveAsset(bookProj, version, item)
        end
        deferred:resolve(item)
      end
    end
  }
  zip.uncompress(options)
end

local function downloadZip(url, filename, bookProj, version, item, deferred)
  print("downloadZip", url, filename)
  request(url .. "?a=" .. os.time(), {
    book = bookProj,
    filename = filename,
    baseDir = system.TemporaryDirectory,
    params = { progress = true },
    onEnded = function(event)
      uncompressZip(filename, event.response.baseDirectory, bookProj, version, item, deferred)
    end,
    onFailed = function(event, status)
      print("bookstore: page zip failed", url, status)
      deferred:reject(status)
      spinner:remove()
    end
  })
end

M.downloadAsset = function(aQueue, selectedBook, version)
  local _version = version or ""
  local item = aQueue:poll()
  if item then
    local deferred = Deferred()

    local url = bookBase(selectedBook) .. selectedBook .. _version .. "/" .. item.asset .. "/" .. item.page .. ".zip"
    downloadZip(
      url,
      selectedBook .. _version .. "_" .. item.asset .. "_" .. item.page .. ".zip",
      selectedBook,
      _version,
      item,
      deferred
    )
    --[[

          local url = URL ..selectedBook.._version.."/"..item.asset.."/"..item.page..".json"
          print("------- downloadAsset --------------")
          print(url)
          print("---------------------")
          local params    = {}
          params.progress = true
          network.download( url.."?a="..os.time(), "GET",
          function(event)
            if ( event.isError ) then
              print( "Network error - pageX.json failed" )
              deferred:reject()
              spinner:remove()
            elseif ( event.phase == "ended" ) then
              if ( math.floor(event.status/100) > 3 ) then
                print( "Network error - assets.json failed", event.status )
                deferred:reject()
                spinner:remove()
                --NOTE: 404 errors (file not found) is actually a successful return,
                --though you did not get a file, so trap for that
              else
                local url = URL ..selectedBook.._version.."/p"..item.page.."/"..item.asset..".zip"
                downloadZip(url, selectedBook.._version.."p"..item.page.."_"..item.asset..".zip",
                selectedBook, _version, item, deferred)
              end
            end
          end,
          params, selectedBook.."page"..item.page..".json", system.TemporaryDirectory )
        -- ]]
    return deferred:promise()
  else
    return nil
  end
end

function M.isUpdateAvailable(book, version)
  print("M.isUpateAvailable", book.name, model.books)
  if version == nil and #model.books[book.name].versions > 0 then
    for k, v in pairs(model.books[name].versions) do
      print(k, v)
      local downloadables = M.getDownloadables(book.name, v)
      if #downloadables > 0 then
        return true
      end
    end
    return false
  else
    local downloadables = M.getDownloadables(book.name, version)
    return #downloadables > 0
  end
end

M.setButtonImage = function(_obj, name, version)
  print("setButtonImage", name, version)
  local params = {}
  local version = version or ""
  local obj = _obj
  local imgName = model.backgroundImg or obj.imagePath:sub(1, obj.imagePath:len() - 4) .. display.imageSuffix .. ".png"
  local _time = os.time()
  params.progress = true
  -- The thumbnail is one of the three fetches a gated book makes, so it goes through the same
  -- base and the same credentials. A failure here stays cosmetic: the fallback below reuses a
  -- cached png, it never turns into a dialog.
  local url = bookBase(name) .. name .. version .. "/" .. imgName .. "?time=" .. _time
  print("download image", obj.name, url)
  --
  local function buttonImageListener(event)
    local path = system.pathForFile(obj.name .. ".png", system.TemporaryDirectory)
    local fhd = io.open(path)
    -- Determine if file exists
    if fhd then
      obj.fill = {
        type = "image",
        filename = obj.name .. ".png",
        baseDir = system.TemporaryDirectory
      }
      fhd:close()
    else
      print("File does not exist!")
    end
  end
  request(url, {
    book = name,
    filename = obj.name .. ".png",
    baseDir = system.TemporaryDirectory,
    params = params,
    onEnded = function(event)
      print("Displaying response image file with " .. obj.name .. ".png")
      obj.fill = {
        type = "image",
        filename = obj.name .. ".png",
        baseDir = system.TemporaryDirectory
      }
    end,
    onFailed = function(event, status)
      print("Network error - download failed: ", status or event.response)
      buttonImageListener(event)
    end
  })
end

function M.isDownloadQueue()
  return false
end

function M.hasDownloaded(book, version)
  print("hasDownloaded", book, version)
  if not book.isDownloadable then
    print("no model.URL means it is embedded")
    return true
  end
  local _ver = version or ""
  local path = system.pathForFile(book.name .. _ver .. "/copyright.txt", system.ApplicationSupportDirectory)
  -- return os.rename(path,path) and true or false
  local f = io.open(path, "r")
  return f ~= nil and io.close(f)
end

M.init = function(_model, onSuccess, onError)
  onDownloadComplete = onSuccess
  onDownloadError = onError
  model = _model
  URL = _model.URL
  manifestErrors = {}
  print("--------fetchAssets---------")
  fetchAssets()
end

return M
