-- kwik/lib/media_staging.lua — get a bundled file that Android refuses to read into a directory it
-- will read, once, without the book knowing about it.
--
-- On Android there is no literal `system.ResourceDirectory` (the files live inside the APK) and
-- Solar2D documents the ban on reading certain types from it by the file-I/O APIs — `.html`, `.htm`,
-- `.3gp`, `.lua`, `.m4v`, `.mp4`, `.png`, `.jpg`, `.ttf` (guide: *readWriteFiles* → "Android File
-- Restrictions"). `native.newVideo` and `native.newWebView` are file-I/O consumers, so a bundled movie
-- or report fails there even though it is in the APK: `layer_video` prints
-- "ERROR: video file not found", `layer_web` shows a blank page.
--
-- The documented workaround is to ship the same bytes under a name the I/O layer accepts — `X.mp4.txt`
-- — and copy them into a writable directory as `X.mp4` on first use. `resolve()` does that for the two
-- layer classes, and only when it is needed:
--
--   * not Android, or an extension Android can read → the caller's path is returned unchanged;
--   * already outside the bundle (a download, a staged copy) → unchanged;
--   * inside the bundle with a `.txt` twin present → the twin is copied (64 KB chunks, byte count
--     verified) into `ApplicationSupportDirectory/media/<path>` and that path is returned;
--   * inside the bundle with no twin → unchanged, so the caller keeps today's behaviour (an error
--     message it already prints) instead of a new one.
--
-- iOS and the Simulator are untouched: `resolve()` short-circuits before doing any I/O.

local M = {}

--: where staged files land, under ApplicationSupportDirectory — the same place downloads use
M.ROOT = "media"

--: 64 KB: a clip can be tens of MB and a phone should not hold it in a Lua string to copy it
local CHUNK = 64 * 1024

--: the extensions Android cannot read from the bundle (the documented list, media subset)
M.BANNED = { mp4 = true, m4v = true, ["3gp"] = true, html = true, htm = true }

M._staged = {}

local function log(fmt, ...)
  print("[kwik] media_staging: " .. string.format(fmt, ...))
end

local function is_android()
  return system.getInfo("platformName") == "Android"
end

--- in_bundle(baseDir) -> true when the caller is reading from the app bundle.
local function in_bundle(baseDir)
  return baseDir == nil or baseDir == system.ResourceDirectory
end

local function extension(path)
  return (tostring(path):match("%.([%w]+)$") or ""):lower()
end

--- abs(rel, baseDir) -> absolute path, built from the directory so a file need not exist yet.
local function abs(rel, baseDir)
  local root = system.pathForFile(nil, baseDir)
  if not root then return nil end
  return (root:gsub("[/\\]+$", "")) .. "/" .. rel
end

local function file_size(path)
  local handle = io.open(path, "rb")
  if not handle then return nil end
  local size = handle:seek("end")
  handle:close()
  return size
end

--- mkdirs(rel) -> true | nil — create every missing parent of `rel` under ApplicationSupport.
local function mkdirs(rel)
  local parent = rel:match("^(.*)/[^/]+$")
  if not parent then return true end
  local built = ""
  for piece in parent:gmatch("[^/]+") do
    built = (built == "") and piece or (built .. "/" .. piece)
    local path = abs(built, system.ApplicationSupportDirectory)
    if not path then return nil end
    if not lfs.attributes(path) then
      local ok, err = pcall(lfs.mkdir, path)
      if not ok then return nil, tostring(err) end
    end
  end
  return true
end

--- copy(twin, dest) -> bytes | nil
local function copy(twin, dest)
  local reader = io.open(twin, "rb")
  if not reader then return nil end
  local total = reader:seek("end") or 0
  reader:seek("set", 0)

  local writer = io.open(dest, "wb")
  if not writer then
    reader:close()
    return nil
  end

  local copied = 0
  while true do
    local chunk = reader:read(CHUNK)
    if not chunk then break end
    if not writer:write(chunk) then
      reader:close() writer:close()
      os.remove(dest)
      return nil
    end
    copied = copied + #chunk
  end
  reader:close()
  writer:close()

  -- a truncated copy is worse than no copy: it would be played or parsed as if it were whole
  if (file_size(dest) or 0) ~= total then
    os.remove(dest)
    return nil
  end
  return copied
end

--- resolve(path, baseDir) -> path, baseDir
---
--- `path` is what the layer was about to load (`UI.props.assetDir .. props.url`) and `baseDir` the
--- directory it was about to load it from. Both come back unchanged unless Android cannot read that
--- file from the bundle and a `.txt` twin exists to stage.
function M.resolve(path, baseDir)
  if path == nil then return path, baseDir end
  if not is_android() then return path, baseDir end
  if not in_bundle(baseDir) then return path, baseDir end
  if not M.BANNED[extension(path)] then return path, baseDir end

  local rel = M.ROOT .. "/" .. tostring(path):gsub("^/+", "")
  local dest = abs(rel, system.ApplicationSupportDirectory)
  if not dest then
    log("no application support directory to read %s from", tostring(path))
    return path, baseDir
  end

  if not file_size(dest) then
    local twin = system.pathForFile(tostring(path):gsub("^/+", "") .. ".txt",
      system.ResourceDirectory)
    if not twin then
      -- nothing staged and nothing to stage: the caller's own error path is the honest one
      return path, baseDir
    end
    local okDirs, errDirs = mkdirs(rel)
    if not okDirs then
      log("cannot create the folder for %s: %s", rel, tostring(errDirs))
      return path, baseDir
    end
    local bytes = copy(twin, dest)
    if not bytes then
      log("copying %s failed; keeping the bundled path", rel)
      return path, baseDir
    end
    log("staged %s (%d bytes) for Android", rel, bytes)
  end

  M._staged[rel] = true
  return rel, system.ApplicationSupportDirectory
end

--- staged(path) -> true when `path` resolved to a staged copy (diagnostics/tests).
function M.staged(path)
  return M._staged[M.ROOT .. "/" .. tostring(path):gsub("^/+", "")] == true
end

return M
