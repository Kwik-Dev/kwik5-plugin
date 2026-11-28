-- recordingManager — the plugin half of `kwik record` (SPEC §25.3–§25.5).
--
-- The Simulator captures its own frames on a timer, using the same
-- `display.captureScreen(false)` + `display.save` pair `serveScreenshot` uses
-- (`kwik/server/index.lua`), so the capture needs no Screen Recording
-- permission and returns exact stage pixels. The CLI waits, reads the PNGs off
-- disk, and assembles them with ffmpeg; it never polls per frame locally.
--
-- One recording at a time (§25.10). The frames are **flat** files in
-- `system.TemporaryDirectory` named `<id>-frame-%05d.png`, so no mkdir is
-- needed. `stop` reports the frame count, the filename pattern, and the
-- **absolute** directory the CLI reads. A Simulator restart loses the in-flight
-- recording, so `stop` with nothing running reports `frames=0`, not an error.
--
-- Routes (wired in `doGet.lua` / `doDelete.lua`, like `interactionManager`):
--   GET    /api/recording/start?fps=<n>&maxFrames=<n>[&force=1]
--   GET    /api/recording/stop
--   GET    /api/recording/status
--   DELETE /api/recording
-- `GET /api/recording/frame/<n>` is deferred (§25.9): only a remote Simulator
-- would need it.

local M = {}

local json = require("json")
local lfs = require("lfs")

-- §25.3: the route caps any recording at this many frames, however long the
-- caller asks for one.
local MAX_FRAMES = 1800
local DEFAULT_FPS = 15

-- The in-flight recording, and the most recent finished one, so `stop` /
-- `DELETE` still answer after the timer has parked itself.
local recording = nil
local lastRecording = nil

-- absoluteTempDir() -> the real path of system.TemporaryDirectory
--
-- `system.TemporaryDirectory` is the baseDir token that `display.save` wants;
-- the CLI needs the path on its own filesystem instead (§25.5).
local function absoluteTempDir()
  local dir = system.pathForFile("", system.TemporaryDirectory) or system.TemporaryDirectory
  return (tostring(dir):gsub("/+$", ""))
end

local function cancelTimer(rec)
  if rec and rec.timer then
    pcall(timer.cancel, rec.timer)
    rec.timer = nil
  end
end

local function captureFrame(rec)
  rec.frame = rec.frame + 1
  local ok, snap = pcall(display.captureScreen, false)
  if ok and snap then
    pcall(display.save, snap, {
      filename = string.format(rec.pattern, rec.frame),
      baseDir = rec.dir,
    })
    pcall(function() snap:removeSelf() end)
  end
end

-- finish parks a recording: cancel its timer and remember it as the last one.
local function finish(rec)
  if rec == nil then
    return
  end
  cancelTimer(rec)
  lastRecording = rec
  if recording == rec then
    recording = nil
  end
end

local function startCapture(id, fps, maxFrames)
  local rec = {
    id = id,
    fps = fps,
    frame = 0,
    maxFrames = maxFrames,
    -- the token, not the absolute path: display.save resolves baseDir itself
    dir = system.TemporaryDirectory,
    pattern = id .. "-frame-%05d.png",
  }
  local delay = math.floor(1000 / fps)
  if delay < 1 then
    delay = 1
  end
  -- `iterations = -1` repeats forever; Solar2D defaults it to 1, so without it
  -- the capture timer fires once and the recording is a single frame
  -- (ISSUES #33). `finish` cancels the timer at `maxFrames`.
  rec.timer = timer.performWithDelay(delay, function()
    -- a force-restart cancels this timer; a late callback must not touch the
    -- new recording's state
    if recording ~= rec then
      return
    end
    captureFrame(rec)
    if rec.frame >= rec.maxFrames then
      finish(rec)
    end
  end, -1)
  return rec
end

-- start(request) -> { id, dir, pattern, fps, frame } | { error=… }
function M.start(request)
  local query = (request and request.querystring) or {}
  local force = query.force == "1" or query.force == "true"

  if recording and not force then
    return {
      error = "already recording",
      id = recording.id,
      dir = absoluteTempDir(),
      pattern = recording.pattern,
      fps = recording.fps,
      frame = recording.frame,
      maxFrames = recording.maxFrames,
    }
  end

  local maxFrames = tonumber(query.maxFrames)
  if not maxFrames then
    return { error = "maxFrames is required" }
  end
  maxFrames = math.floor(maxFrames)
  if maxFrames < 1 then
    return { error = "maxFrames must be a positive number" }
  end
  if maxFrames > MAX_FRAMES then
    maxFrames = MAX_FRAMES
  end

  local fps = tonumber(query.fps) or DEFAULT_FPS
  fps = math.floor(fps)
  if fps < 1 then
    fps = DEFAULT_FPS
  end

  if recording then
    -- force=1: drop the in-flight recording and restart
    finish(recording)
  end

  local rec = startCapture("kwikrec-" .. os.time(), fps, maxFrames)
  recording = rec

  return {
    id = rec.id,
    dir = absoluteTempDir(),
    pattern = rec.pattern,
    fps = rec.fps,
    frame = rec.frame,
  }
end

-- stop(request) -> { id, dir, pattern, fps, frames }
function M.stop(request)
  local rec = recording
  if rec then
    finish(rec)
  else
    -- the loop parked itself at maxFrames, or a force-restart replaced it:
    -- report how many frames it actually wrote
    rec = lastRecording
  end
  if rec then
    return {
      id = rec.id,
      dir = absoluteTempDir(),
      pattern = rec.pattern,
      fps = rec.fps,
      frames = rec.frame,
    }
  end
  -- nothing at all: never started, or lost to a Simulator restart — report
  -- frames=0 rather than an error (§25.3)
  return {
    dir = absoluteTempDir(),
    frames = 0,
  }
end

-- status(request) -> { recording=true, id, frame, maxFrames } | { recording=false }
function M.status(request)
  if recording then
    return {
      recording = true,
      id = recording.id,
      frame = recording.frame,
      maxFrames = recording.maxFrames,
    }
  end
  return { recording = false }
end

local function removeFrames(id)
  local dir = absoluteTempDir()
  -- an id removes exactly that recording's frames; after a Simulator restart
  -- there is no id, so sweep every frame this feature wrote
  local prefix = id and (id .. "-frame-") or "kwikrec-"
  local removed = 0
  local ok, iter, dirObj = pcall(lfs.dir, dir)
  if not ok or type(iter) ~= "function" then
    return 0
  end
  for file in iter, dirObj do
    if type(file) == "string"
      and file:sub(1, #prefix) == prefix
      and file:match("%-frame%-%d+%.png$") then
      if os.remove(dir .. "/" .. file) then
        removed = removed + 1
      end
    end
  end
  return removed
end

-- remove(request) -> { removed=true }
function M.remove(request)
  if recording then
    finish(recording)
  end
  local id = lastRecording and lastRecording.id or nil
  removeFrames(id)
  lastRecording = nil
  return { removed = true }
end

-- handleGet(args, request) -> JSON string
--
-- `args` is the split path (`{"api","recording","start"}`), the shape
-- doGet.lua already parses. `harness` is accepted for symmetry with
-- interactionManager but the capture loop does not need the UI.
function M.handleGet(args, request, harness)
  local action = args and args[3]
  if action == "start" then
    return json.encode(M.start(request))
  elseif action == "stop" then
    return json.encode(M.stop(request))
  elseif action == "status" then
    return json.encode(M.status(request))
  end
  return json.encode({ error = "unknown recording action: " .. tostring(action) })
end

-- handleDelete(args, request) -> JSON string
function M.handleDelete(args, request, harness)
  return json.encode(M.remove(request))
end

return M
