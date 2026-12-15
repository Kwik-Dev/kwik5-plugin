local M = {}

local json = require("json")
local helper = require("server.helper")
local buttons = require(kwikGlobal.ROOT.."editor.parts.buttons")
local nanostores = require("nanostores.index")

local MAX_EVENTS = 64
local MAX_STEP_MS = 1000
local MAX_SETTLE_MS = 3000
local BOOK_SETTLE_MS = 120
local PAGE_SETTLE_MS = 250

local EDITOR_CHANNELS = {
  select = true,
  alt = true,
  control = true,
  rightClick = true,
}

local SCENE_CHANNELS = {
  tap = true,
  touch = true,
  swipe = true,
  accelerometer = true,
  release = true,
}

local SWIPE_DIRECTIONS = {
  up = true,
  down = true,
  left = true,
  right = true,
}

-- liveView(harness, name) -> the editor view instance the UI drives, or nil.
--
-- `require(ROOT .. "editor.action." .. name)` hands back a fresh module table,
-- not the instance the editor is using, so its `objs`/`commandMap` are empty even
-- while the panel shows rows. `kwik/editor/index.lua:177` keeps the real ones in
-- `editor.views`.
local function liveView(harness, name)
  local editor = harness and harness.UI and harness.UI.editor
  -- Last match wins: the panel rebuilds these views (`createTable` runs again when
  -- the store fires), and the first entry in `editor.views` is then the stale one —
  -- which answered "no rows" while the screen plainly showed rows.
  local found
  for _, view in ipairs((editor and editor.views) or {}) do
    local viewName = tostring(view.name or "")
    if viewName == name or viewName == ("action." .. name) then
      found = view
    end
  end
  return found
end

-- selectorOf(harness, name) -> the live selector bar instance, or nil.
--
-- `editor/index.lua:268-286` publishes the three bars as `harness.selectors`, so
-- this reads the instance the UI drives. The name is the field on that module,
-- which is why the page bar is `projectPageSelector` and the table it is reached
-- by is `pageSelector`.
local function selectorOf(harness, name)
  local selectors = harness and harness.selectors
  return selectors and selectors[name] or nil
end

local EDITOR_TABLES = {
  layerTable = function(harness) return harness.layerTable end,
  bookTable = function(harness) return harness.bookTable end,
  pageTable = function(harness) return harness.pageTable end,
  assetTable = function() return require(kwikGlobal.ROOT.."editor.asset.assetTable") end,
  variableTable = function() return require(kwikGlobal.ROOT.."editor.variable.variableTable") end,
  timerTable = function() return require(kwikGlobal.ROOT.."editor.timer.timerTable") end,
  groupTable = function() return require(kwikGlobal.ROOT.."editor.group.groupTable") end,
  -- D14 (kwik5-CLI docs/EDITOR.md §4.11): the action panel's editing surfaces,
  -- plus the action list the Edit button acts on. Resolved from the **live**
  -- editor views, never from `require`: a module required here is a second copy
  -- with an empty `objs`/`commandMap`, which answered "not found" for rows that
  -- were plainly visible on screen. `editor.views[i]` holds the instances the UI
  -- itself drives (`kwik/editor/index.lua:177`).
  commandbox  = function(harness)
    local store = harness and harness.UI and harness.UI.editor and harness.UI.editor.viewStore
    return liveView(harness, "commandbox") or (store and store.commandbox) or nil
  end,
  commandView = function(harness) return liveView(harness, "commandView") end,
  actionCommandTable = function(harness) return liveView(harness, "actionCommandTable") end,
  actionTable = function(harness) return liveView(harness, "actionTable") end,
  -- D15 (kwik5-CLI docs/EDITOR.md §4.12): the three selector bars. A row here is
  -- a **tab**, not an item, and selecting it is what opens the table beside it —
  -- the assets bar's Audio/Video tabs are how `assetTable` gets rows at all
  -- (SPEC §9.0: "empty unless assets are read for the page").
  --
  -- Resolved from `harness.selectors`, the instance `editor/index.lua:268-286`
  -- puts there, never from `require`: a module required here is a second copy
  -- with empty `objs`, which is the same trap `liveView` documents above.
  assetsSelector    = function(harness) return selectorOf(harness, "assetsSelector") end,
  componentSelector = function(harness) return selectorOf(harness, "componentSelector") end,
  pageSelector      = function(harness) return selectorOf(harness, "projectPageSelector") end,
}

-- D14 tables are not matched by name the way a layer is, so `findRow` cannot
-- serve them: commandView's rows *are* command classes (`obj.name`), and
-- commandbox's rows are the entries of ONE class — the box's own `command` —
-- picked by position. Each resolver returns a row or a diagnosis.
-- The panel's editing surfaces only have rows once the action editor is open, and
-- opening it is the job of the Edit button, whose handler dispatches
-- `editor.action.selectAction{action = lastTarget.action}` (actionTableListener.lua:66-76).
-- A CLI selection on commandView/commandbox therefore has to perform that same
-- step first, or it is addressing an empty panel.
--
-- It dispatches the *event* the button dispatches, not the button widget: tapping
-- the widget runs mui layout on a tree that is not always built (the button path
-- failed in materialui/mui-button.lua:572 when driven this way), while the event
-- is the same call the button makes and carries no widget state.
local function openActionEditor(ctx, action)
  if ctx == nil or ctx.UI == nil or action == nil or action == "" then
    return false, "no action to open"
  end
  local app = ctx.UI.scene and ctx.UI.scene.app
  if app == nil or type(app.dispatchEvent) ~= "function" then
    return false, "no app to dispatch through"
  end
  app:dispatchEvent {
    name = "editor.action.selectAction",
    action = action,
    UI = ctx.UI,
  }
  return true, nil
end

-- pickTab(tableObj, payload, ctx, what) -> a row that selects one tab, or a diagnosis.
--
-- `payload.layer` is the tab, by the label a reader sees (`Audio`), by the store
-- it opens (`audios`) or by the command it dispatches (`selectAudioAsset`) — the
-- three names a selector row carries. The row this returns is not the widget: it
-- is the stimulus the widget would send, which is what §4.10 rule 3 asks for and
-- what makes a tab selectable while its panel is still closed.
local function pickTab(tableObj, payload, ctx, what)
  local want = payload.layer
  if want == nil or want == "" then
    return nil, what .. " needs a tab to select (its label, store or command)"
  end
  local rows = tableObj.objs
  if rows == nil or #rows == 0 then
    return nil, what .. " has no tabs (the panel has not created it yet)"
  end

  local match
  for i = 1, #rows do
    local row = rows[i]
    if row.text == want or row.store == want or row.command == want then
      match = row
      break
    end
  end
  if match == nil then
    local seen = {}
    for i = 1, #rows do
      local text = rows[i].text
      if text ~= nil and text ~= "" then
        seen[#seen + 1] = tostring(text)
      end
    end
    return nil, string.format("tab not found in %s: %s (tabs: %s)", what,
      tostring(want), table.concat(seen, ", "))
  end

  return {
    text = match.text,
    store = match.store,
    command = match.command,
    -- dispatchEditor resolves `tap` (`interactionManager.lua:~530`); this is the
    -- pair of calls the widget's own handler makes, minus the highlight colour
    -- the panel repaints when the store fires.
    tap = function()
      if type(tableObj.show) == "function" then
        tableObj:show()
      end
      if match.store ~= nil and type(tableObj.onClick) == "function" then
        tableObj:onClick(true, match.store)
        return
      end
      local app = ctx and ctx.UI and ctx.UI.scene and ctx.UI.scene.app
      if app == nil or type(app.dispatchEvent) ~= "function" then
        error("no app to dispatch through")
      end
      app:dispatchEvent {
        name = "editor.selector." .. tostring(match.command),
        UI = ctx.UI,
        show = true,
      }
    end,
  }, nil
end

local PICK_ROW = {
  -- A selector's rows are its tab widgets (`selectorBase.lua` `self.objs`), each
  -- carrying `text` (the label a reader sees), `store` (the nanostore the tab
  -- opens) and `command` (the event it dispatches). `row:tap` cannot serve them:
  -- that handler is attached by `selector:show()` only, so a panel nobody has
  -- opened would answer "row has neither a touch nor a tap method" for a tab the
  -- reader can see. This performs the two calls that handler makes.
  assetsSelector    = function(t, p, c) return pickTab(t, p, c, "assetsSelector") end,
  componentSelector = function(t, p, c) return pickTab(t, p, c, "componentSelector") end,
  pageSelector      = function(t, p, c) return pickTab(t, p, c, "pageSelector") end,
  commandView = function(tableObj, payload, ctx)
    local class = payload.class
    if class == nil or class == "" then
      return nil, "commandView needs a command class (payload.class)"
    end    if payload.index ~= nil then
      return nil, "commandView takes a command class, not an index"
    end
    if not tableObj.commandMap or next(tableObj.commandMap) == nil then
      local ok, why = openActionEditor(ctx, payload.action)
      if not ok then
        return nil, "commandView has no rows and cannot be opened: " .. tostring(why) ..
          " (pass --action <name> so it can open that action)"
      end
    end
    -- Rows are mui widgets whose key is `self.name .. "-" .. v.name` (a category
    -- such as "action-Page"), while the text a reader sees is `v.name`. Match the
    -- key first, then the visible text, so `--class Page` means what it looks
    -- like and `--class action-Page` still works.
    local row = tableObj.commandMap and tableObj.commandMap[class]
    if row == nil and tableObj.commandMap then
      -- The key is `<view name>-<v.name>`, e.g. "action.commandView-Page", and the
      -- mui widget carries no `.text`, so the readable name is the part after the
      -- last dash. `self.name` varies by install ("action" vs "action.commandView"),
      -- which is why the prefix is not assumed.
      for key, candidate in pairs(tableObj.commandMap) do
        local suffix = tostring(key):match("%-(.+)$")
        if suffix == class
          or candidate.text == class
          or (candidate.muiOptions and candidate.muiOptions.name == class) then
          row = candidate
          break
        end
      end
    end
    if row == nil then
      local n, sample = 0, {}
      for name in pairs(tableObj.commandMap or {}) do
        n = n + 1
        if n <= 4 then sample[#sample + 1] = tostring(name) end
      end
      return nil, string.format("command class not found in commandView: %s (view %s, %d keys: %s)",
        tostring(class), tostring(tableObj.name), n, table.concat(sample, ", "))
    end
    return row, nil
  end,

  commandbox = function(tableObj, payload)
    local class = payload.class
    if class == nil or class == "" then
      return nil, "commandbox needs a command class (payload.class)"
    end
    if tableObj.command ~= class then
      return nil, string.format("commandbox is showing %s, not %s",
        tostring(tableObj.command), tostring(class))
    end
    local rows = tableObj.objs
    if rows == nil or #rows == 0 then
      -- setValue builds rows only `if model`, and the existing-row branch of
      -- selectActionCommand passes nil (controller/selectActionCommand.lua:71),
      -- so an empty box here is a miss, never a no-op (D14).
      return nil, "commandbox has no entries for " .. tostring(class) ..
        " in this mode; selecting an existing action leaves the box empty"
    end
    local index = tonumber(payload.index)
    if index == nil then
      return nil, "commandbox needs an index (payload.index) to pick an entry inside " .. tostring(class)
    end
    local row = rows[index]
    if row == nil then
      return nil, string.format("commandbox has %d entries for %s; index %d is a miss",
        #rows, tostring(class), index)
    end
    return row, nil
  end,

  -- Rows are the page's actions: `obj.action = obj.text = <action name>`
  -- (actionTable.lua:128-135). The table's own **Edit** button is addressed as
  -- `class = "edit"`: it is what turns a selected row into an open action editor
  -- (`editHandler`, actionTableListener.lua:66-76), and it lives on the table
  -- (`self.editButton`), not in `objs`.
  --
  -- The two are one sequence, not two independent selections: the row click sets
  -- `lastTarget`, the Edit click reads it. Edit before any row click is a silent
  -- no-op in the panel, so it is reported here instead.
  actionTable = function(tableObj, payload)
    local class = payload.class
    if class == nil or class == "" then
      return nil, "actionTable needs an action name, or class = edit"
    end
    if class == "edit" then
      local edit = tableObj.editButton
      if edit == nil then
        return nil, "actionTable has no Edit button yet"
      end
      if tableObj.lastTarget == nil then
        return nil, "actionTable has no selected row; select one before Edit " ..
          "(editHandler reads lastTarget, actionTableListener.lua:68)"
      end
      return edit, nil
    end
    for _, row in pairs(tableObj.objs or {}) do
      if row.action == class or row.text == class then
        return row, nil
      end
    end
    return nil, "action not found in actionTable: " .. tostring(class)
  end,
}

local function schedule(ms, fn)
  ms = tonumber(ms) or 0
  if ms <= 0 then
    return false
  end
  if type(timer) ~= "table" or type(timer.performWithDelay) ~= "function" then
    return false
  end
  timer.performWithDelay(math.floor(ms), fn)
  return true
end

local function waitMs(ms)
  ms = tonumber(ms) or 0
  if ms <= 0 then
    return
  end
  local start = system.getTimer()
  while system.getTimer() - start < ms do end
end

local function writeResponse(response, result)
  if response == nil then
    return
  end
  local ok, err = pcall(function()
    if type(response.contentType) == "function" then
      response:contentType("application/json")
    end
    response:write(json.encode(result))
  end)
  if not ok then
    print("[interaction] failed to write response:", tostring(err))
  end
end

local function markDeferred(response)
  if response then
    response._deferred = true
  end
end

local function storeValue(store)
  if store == nil then
    return nil
  end
  local ok, value = pcall(nanostores.getValue, store)
  if ok then
    return value
  end
  return nil
end

local function splitPath(layer)
  local out = {}
  for segment in tostring(layer):gmatch("[^/]+") do
    out[#out + 1] = segment
  end
  return out
end

local function stripTreePrefix(text)
  if type(text) ~= "string" then
    return text
  end
  return (text:gsub("^[├└]%s*", ""))
end

local function matchRow(rows, layer)
  for i = 1, #rows do
    local row = rows[i]
    if row.layer == layer or row.page == layer or row.book == layer or row.name == layer then
      return row
    end
    if row.asset and (row.asset.name == layer or row.text == layer) then
      return row
    end
    if stripTreePrefix(row.text) == layer then
      return row
    end
  end
  return nil
end

local function findClassRow(row, class, tableObj)
  if class == nil or class == "" then
    return nil, nil
  end
  if row.classEntries then
    for i = 1, #row.classEntries do
      local classRow = row.classEntries[i]
      if classRow.class == class then
        return classRow, nil
      end
    end
  end
  if tableObj and type(tableObj.findClassObj) == "function" then
    local classRow = tableObj.findClassObj(row, class)
    if classRow then
      return classRow, nil
    end
  end
  return nil, "class not found: " .. tostring(class)
end

local function findRow(tableObj, key, layer, class)
  if tableObj == nil then
    return nil, "table not loaded: " .. tostring(key)
  end
  local rows = tableObj.objs
  if rows == nil then
    return nil, "table not loaded: " .. tostring(key)
  end

  local row
  if key == "layerTable" and type(tableObj.findObj) == "function" then
    row = tableObj.findObj(rows, splitPath(layer), 1)
  else
    row = matchRow(rows, layer)
  end
  if row == nil then
    return nil, "layer not found for table '" .. tostring(key) .. "': " .. tostring(layer)
  end

  if class ~= nil and class ~= "" then
    local classRow, classErr = findClassRow(row, class, tableObj)
    if classRow == nil then
      return nil, classErr
    end
    return classRow, nil
  end
  return row, nil
end

local function resolveTarget(payload, channel)
  if channel == "tap" then
    if payload.table ~= nil then
      local key = tostring(payload.table)
      if EDITOR_TABLES[key] == nil then
        return nil, false, "unknown table: " .. key
      end
      return key, true, nil
    end
    return nil, false, nil
  end

  if EDITOR_CHANNELS[channel] then
    local key = payload.table and tostring(payload.table) or "layerTable"
    if EDITOR_TABLES[key] == nil then
      return nil, false, "unknown table: " .. key
    end
    return key, true, nil
  end

  if SCENE_CHANNELS[channel] then
    return nil, false, nil
  end

  return nil, false, "unsupported channel: " .. tostring(channel)
end

local function sampleState(obj)
  if obj == nil then
    return nil
  end
  return {
    x = obj.x,
    y = obj.y,
    alpha = obj.alpha,
    xScale = obj.xScale,
    yScale = obj.yScale,
    rotation = obj.rotation,
    isSelected = obj.isSelected,
  }
end

local function editorState(UI)
  local editor = UI.editor or {}
  local options = buttons and buttons.contextMenuOptions
  local selections = editor.selections
  return {
    book = UI.book,
    page = UI.page,
    currentBook = editor.currentBook,
    currentPage = editor.currentPage,
    currentLayer = editor.currentLayer,
    currentClass = editor.currentClass,
    contextMenuLayer = options and options.layer,
    selections = type(selections) == "table" and #selections or nil,
  }
end

local function installCapture(target)
  if target == nil then
    return nil
  end
  local ok, orig = pcall(function() return target.dispatchEvent end)
  if not ok or type(orig) ~= "function" then
    return nil
  end
  local hadOwn = type(target) == "table" and rawget(target, "dispatchEvent") ~= nil
  local seen = {}
  target.dispatchEvent = function(self, params)
    local eventName = params
    if type(params) == "table" then
      eventName = params.name
    end
    seen[#seen + 1] = tostring(eventName)
    return orig(self, params)
  end
  return {
    seen = seen,
    restore = function()
      if type(target) == "table" and not hadOwn then
        rawset(target, "dispatchEvent", nil)
      else
        target.dispatchEvent = orig
      end
    end,
  }
end

local function withCapture(UI, fn)
  local sceneCapture = installCapture(UI.scene)
  local appCapture = UI.scene and installCapture(UI.scene.app) or nil
  local ok, err = pcall(fn)
  if sceneCapture then sceneCapture.restore() end
  if appCapture then appCapture.restore() end
  return (sceneCapture and sceneCapture.seen) or {}, (appCapture and appCapture.seen) or {}, ok, err
end

local swipeEventNameCache = nil
local function swipeEventName()
  if swipeEventNameCache ~= nil then
    return swipeEventNameCache
  end
  swipeEventNameCache = "swipe"
  local ok, gesture = pcall(require, "dmc_gesture")
  if ok and type(gesture) == "table" and type(gesture.SWIPE_EVENT) == "string" then
    swipeEventNameCache = gesture.SWIPE_EVENT
  end
  return swipeEventNameCache
end

-- `properties.btaps` lives on the layer module, not on the display object, so
-- the default has to be read back out of the loaded module (SPEC 2.1).
local function findLayerBtaps(layerName)
  for _, mod in pairs(package.loaded) do
    if type(mod) == "table" and type(mod.properties) == "table" then
      if mod.properties.target == layerName and type(mod.properties.btaps) == "number" then
        return mod.properties.btaps
      end
    end
  end
  return nil
end

local function resolveNumTaps(payload, obj, layerName)
  if type(payload.numTaps) == "number" then
    return payload.numTaps
  end
  if type(obj.btaps) == "number" then
    return obj.btaps
  end
  if type(obj.properties) == "table" and type(obj.properties.btaps) == "number" then
    return obj.properties.btaps
  end
  local btaps = findLayerBtaps(layerName)
  if btaps ~= nil then
    return btaps
  end
  return 1
end

local function dispatchEditor(payload, row, tableObj, ctx, warnings)
  local inject = payload.target ~= false
  local channel = payload.channel

  tableObj.altDown = ctx.holdAlt or (channel == "alt")
  tableObj.controlDown = ctx.holdControl or (channel == "control")
  if buttons then
    buttons.isLoaded = false
  end

  local selectedBefore = row.isSelected
  local route = "editor:row.touch"
  local fn
  if channel == "rightClick" then
    route = "editor:row.dispatchEvent:mouse"
    fn = function()
      row:dispatchEvent {
        name = "mouse",
        target = inject and row or nil,
        isSecondaryButtonDown = true,
        x = payload.x or row.x,
        y = payload.y or row.y,
      }
    end
  else
    -- Editor tables do not agree on the row method: layerTable and bookTable
    -- rows carry `touch`, pageTable rows carry `tap` (SPEC 1.1, section 2).
    -- select/alt/control/tap are one stimulus, so resolve the method here.
    local usesTouch = type(row.touch) == "function"
    local usesTap = type(row.tap) == "function"
    if usesTouch then
      route = "editor:row.touch"
      fn = function() row:touch({phase = "ended"}) end
    elseif usesTap then
      route = "editor:row.tap"
      fn = function() row:tap({phase = "ended"}) end
    elseif type(row.callBack) == "function" then
      -- mui widgets (`components/mui/icon.lua:77-79`) carry no `tap`: they store
      -- the handler the caller passed as `callBack`, and their own internal
      -- listener invokes it with an event whose `target` is the widget. Calling
      -- it is still the widget's own handler, which is what §4.10 rule 3 asks
      -- for — synthesising an `event` for a row that has no method is the thing
      -- it forbids. assetTable rows are mui icons too, so they land here.
      route = "editor:row.callBack"
      fn = function() row.callBack({name = "tap", target = row, numTaps = 1, phase = "ended"}) end
    else
      return route, false, "row has neither a touch nor a tap method", inject
    end
  end

  local ok, err = pcall(fn)

  if not ctx.holdAlt and not ctx.keepModifiers then
    tableObj.altDown = ctx.prevAlt
  end
  if not ctx.holdControl and not ctx.keepModifiers then
    tableObj.controlDown = ctx.prevCtrl
  end

  if channel == "rightClick" then
    local options = buttons and buttons.contextMenuOptions
    if options == nil then
      warnings[#warnings + 1] = "context menu was not populated; the row must be selected first"
    elseif row.layer ~= nil and options.layer == nil and not selectedBefore then
      -- layerTableCommands.mouseHandler only opens the menu for a selected row
      -- (SPEC_interaction_endpoint.md 2.0). Page/book rows do not carry .layer.
      warnings[#warnings + 1] = "context menu was not populated; the row must be selected first"
    end
  end

  return route, ok, err, inject
end

local function dispatchScene(payload, obj, warnings)
  local inject = payload.target ~= false
  local channel = payload.channel

  local numTaps = resolveNumTaps(payload, obj, payload.layer)
  local x = payload.x
  if x == nil and payload.deltaX ~= nil then
    x = obj.x + payload.deltaX
  end
  if x == nil then
    x = obj.x
  end
  local y = payload.y
  if y == nil and payload.deltaY ~= nil then
    y = obj.y + payload.deltaY
  end
  if y == nil then
    y = obj.y
  end

  local route = "scene:dispatchEvent:" .. channel
  local fn
  if channel == "tap" then
    fn = function()
      obj:dispatchEvent {name = "tap", target = inject and obj or nil, numTaps = numTaps}
    end
  elseif channel == "touch" then
    if payload.phase == nil then
      return route, false, "phase is required for channel touch", inject, numTaps
    end
    fn = function()
      obj:dispatchEvent {
        name = "touch",
        phase = payload.phase,
        target = inject and obj or nil,
        id = payload.id or 1,
        x = x,
        y = y,
      }
    end
  elseif channel == "swipe" then
    local direction = payload.direction
    if direction == nil then
      direction = "left"
      warnings[#warnings + 1] = "swipe direction defaulted to left"
    elseif not SWIPE_DIRECTIONS[direction] then
      return route, false, "invalid swipe direction: " .. tostring(direction), inject, numTaps
    end
    -- layer_swipe registers with Gesture.SWIPE_EVENT ("swipe_event"), not
    -- "swipe", so the dispatched name must match or the handler never runs.
    local eventName = swipeEventName()
    route = "scene:dispatchEvent:" .. eventName
    fn = function()
      obj:dispatchEvent {
        name = eventName,
        phase = "ended",
        direction = direction,
        target = inject and obj or nil,
      }
    end
  elseif channel == "accelerometer" then
    fn = function()
      obj:dispatchEvent {
        name = "accelerometer",
        target = inject and obj or nil,
        xGravity = payload.xGravity or 0,
        yGravity = payload.yGravity or 0,
        zGravity = payload.zGravity or 0,
      }
    end
  elseif channel == "release" then
    route = "scene:obj.on"
    if type(obj.on) ~= "function" then
      return route, false, "obj.on missing; this layer is not a widget button", inject, numTaps
    end
    fn = function()
      obj.on({target = inject and obj or nil})
    end
  else
    return route, false, "unsupported channel: " .. tostring(channel), inject, numTaps
  end

  local ok, err = pcall(fn)
  return route, ok, err, inject, numTaps
end

local function validate(payload)
  if type(payload) ~= "table" then
    return {success = false, error = "Invalid JSON body"}
  end
  if type(payload.channel) ~= "string" then
    return {success = false, error = "channel is required"}
  end
  if payload.layer == nil or payload.layer == "" then
    return {success = false, channel = payload.channel, error = "layer is required"}
  end
  return nil
end

local function performDispatch(payload, harness, warnings, ctx)
  local channel = payload.channel

  local key, isEditor, resolveErr = resolveTarget(payload, channel)
  if resolveErr then
    return {
      success = false,
      channel = channel,
      layer = payload.layer,
      error = resolveErr,
      warnings = warnings,
    }
  end

  ctx = ctx or {
    holdAlt = false,
    holdControl = false,
    keepModifiers = false,
  }

  if ctx.keepModifiers == nil then
    ctx.keepModifiers = false
  end

  -- A human-equivalent click on the panel's **Edit** button, asked for by the
  -- caller (`payload.edit = true`) instead of simulated by tapping the widget.
  -- The button's handler is one line — it dispatches `editor.action.selectAction`
  -- with `lastTarget.action` (actionTableListener.lua:66-76) — and tapping the
  -- widget itself runs mui layout that is not always built (it failed in
  -- materialui/mui-button.lua:572 when driven this way). Dispatching the event the
  -- button dispatches is the same call without the widget state.
  --
  -- `payload.action` names the action to open; it is required, because `lastTarget`
  -- is only set by a row click and a caller that never clicked has none.
  if isEditor and payload.edit == true then
    if payload.action == nil or payload.action == "" then
      return {
        success = false, channel = channel, table = key, layer = payload.layer,
        error = "edit needs the action to open (payload.action)", warnings = warnings,
      }
    end
    local app = harness and harness.UI and harness.UI.scene and harness.UI.scene.app
    if app == nil or type(app.dispatchEvent) ~= "function" then
      return {
        success = false, channel = channel, table = key, layer = payload.layer,
        error = "no app to dispatch the Edit event through", warnings = warnings,
      }
    end
    local ok, err = pcall(function()
      app:dispatchEvent {
        name = "editor.action.selectAction",
        action = payload.action,
        UI = harness.UI,
      }
    end)
    return {
      success = ok, channel = channel, table = key, layer = payload.layer,
      action = payload.action, route = "editor:action.open",
      error = (not ok) and tostring(err) or nil, warnings = warnings,
    }
  end

  -- D13/#45: an actionCommand row is not a row you can match by name — it is the
  -- Nth entry of the action's stored command list. Selecting it is the one thing
  -- that publishes actionCommandPropsStore from the STORED model
  -- (actionCommandTableListener.lua:44-48 dispatches selectActionCommand with
  -- index + commandClass), which is what a human click on the row does. Driving it
  -- here keeps that same two-step shape: decode the action the way selectAction
  -- does, then dispatch the same event the row dispatches.
  if isEditor and key == "actionCommandTable" then
    local action = payload.action
    local index = tonumber(payload.index)
    local ui = harness and harness.UI
    if action == nil or action == "" or index == nil then
      return {
        success = false, channel = channel, table = key, layer = payload.layer,
        error = "actionCommandTable needs the action and a 1-based index (payload.action, payload.index)",
        warnings = warnings,
      }
    end
    local App = require(kwikGlobal.ROOT .. "controller.Application").get()
    local book, page = App.name, ui and ui.page
    if book == nil or page == nil then
      return {
        success = false, channel = channel, table = key, layer = payload.layer,
        error = "no book or page to read the action from",
        warnings = warnings,
      }
    end
    local okReq, model = pcall(require, "App." .. book .. ".commands." .. page .. "." .. action)
    if not okReq or type(model) ~= "table" or type(model.model) ~= "string" then
      return {
        success = false, channel = channel, table = key, layer = payload.layer,
        error = "action not found: " .. tostring(book) .. "/" .. tostring(page) .. "/" .. tostring(action),
        warnings = warnings,
      }
    end
    local decoded = require("json").decode(model.model)
    local actions = decoded and decoded.actions or {}
    local entry = actions[index]
    if entry == nil then
      return {
        success = false, channel = channel, table = key, layer = payload.layer,
        error = string.format("%s has %d actionCommand(s); index %d is a miss",
          tostring(action), #actions, index),
        warnings = warnings,
      }
    end
    -- Keep the pcall's message. Without it the response said `success: false` and nothing
    -- else, which is what #54 reported: the dispatch really did raise, in the props panel's
    -- own debug print, and no caller could see why.
    local dispatched, dispatchErr = pcall(function()
      ui.scene.app:dispatchEvent {
        name = "editor.action.selectAction",
        action = action,
        UI = ui,
      }
      -- The row's own listener does two things before it dispatches: it marks the
      -- row selected (`layerTableCommands.singleSelection`) and only then sends
      -- selectActionCommand. Dispatching alone published the props table but left
      -- the row unhighlighted, i.e. a panel that did not agree with its list.
      local tableObj = liveView(harness, "actionCommandTable")
      local row = tableObj and tableObj.objs and tableObj.objs[index]
      if row == nil then
        -- Reported, not swallowed: a silent pcall here made "row not on screen"
        -- indistinguishable from "row highlighted".
        warnings[#warnings + 1] = "actionCommandTable row " .. tostring(index) ..
          " is not laid out yet; the props table was published but the row is not highlighted"
      else
        local selected = pcall(function()
          require(kwikGlobal.ROOT .. "editor.parts.layerTableCommands")
            .singleSelection(tableObj, row)
        end)
        if not selected then
          warnings[#warnings + 1] = "row selection failed for index " .. tostring(index)
        end
      end
      ui.scene.app:dispatchEvent {
        name = "editor.action.selectActionCommand",
        UI = ui,
        index = index,
        commandClass = (row and row.action) or entry,
      }
    end)
    return {
      success = dispatched, channel = channel, table = key, layer = payload.layer,
      action = action, index = index, command = entry.command,
      route = "editor:actionCommand", warnings = warnings,
      error = (not dispatched) and tostring(dispatchErr) or nil,
    }
  end

  local tableObj, row
  local obj
  if isEditor then
    tableObj = EDITOR_TABLES[key](harness)
    if tableObj == nil then
      -- A view the panel has not created yet is a diagnosis, not a nil to index:
      -- without this the handler died with "attempt to index local 'tableObj'"
      -- (interactionManager.lua:159) and the operator saw an empty response.
      return {
        success = false, channel = channel, table = key, layer = payload.layer,
        error = "table not loaded: " .. tostring(key) .. " (the panel has not created it yet)",
        warnings = warnings,
      }
    end
    local rowErr
    if PICK_ROW[key] then
      row, rowErr = PICK_ROW[key](tableObj, payload, {UI = harness and harness.UI})
    else
      row, rowErr = findRow(tableObj, key, payload.layer, payload.class)
    end
    if row == nil then
      return {
        success = false,
        channel = channel,
        table = key,
        layer = payload.layer,
        error = rowErr,
        warnings = warnings,
      }
    end
    obj = row
    ctx.prevAlt = tableObj.altDown
    ctx.prevCtrl = tableObj.controlDown
  else
    if payload.class ~= nil and payload.class ~= "" then
      warnings[#warnings + 1] = "class is ignored for scene channels"
    end
    obj = harness.UI.sceneGroup[payload.layer]
    if obj == nil then
      return {
        success = false,
        channel = channel,
        layer = payload.layer,
        error = "layer not found for channel '" .. channel .. "': " .. tostring(payload.layer),
        warnings = warnings,
      }
    end
  end

  local before = sampleState(obj)
  local route, dispatchOk, dispatchErr, inject, numTaps = "", nil, nil, payload.target ~= false, nil

  local seen, appSeen = withCapture(harness.UI, function()
    if isEditor then
      route, dispatchOk, dispatchErr, inject = dispatchEditor(payload, row, tableObj, ctx, warnings)
    else
      route, dispatchOk, dispatchErr, inject, numTaps = dispatchScene(payload, obj, warnings)
    end
  end)

  if not inject then
    warnings[#warnings + 1] = "target suppressed; handler may not find its props"
  end

  local silent = false
  local evidence = dispatchOk
  local usesListener = not isEditor and channel ~= "release"

  if not dispatchOk then
    evidence = false
  elseif isEditor then
    -- Editor dispatch has no listener registry to observe, so the only
    -- observable outcome is the context menu for rightClick.
    if channel == "rightClick" then
      local options = buttons and buttons.contextMenuOptions
      evidence = options ~= nil and not (row.layer ~= nil and options.layer == nil)
    end
  elseif usesListener then
    if #seen > 0 then
      evidence = true
    elseif payload.expectNoEvents == true then
      evidence = true
    else
      silent = true
      evidence = false
      warnings[#warnings + 1] =
        "no scene events captured; the dispatch may have been silent (the channel may not match this layer)"
    end
  end

  local result = {
    success = dispatchOk,
    channel = channel,
    route = route,
    layer = payload.layer,
    class = payload.class,
    table = key,
    numTaps = numTaps,
    eventDispatched = dispatchOk,
    targetInjected = inject,
    silent = silent,
    evidence = evidence,
    stateBefore = before,
    stateAfter = sampleState(obj),
    sceneEvents = seen,
    appEvents = appSeen,
    warnings = warnings,
    error = dispatchOk and nil or tostring(dispatchErr),
  }
  if isEditor then
    result.editorState = editorState(harness.UI)
  end
  return result, obj
end

-- Ordering preconditions (SPEC_interaction_endpoint.md 3.4):
--   1. a book switch only lands on a later frame, so the page switch must wait
--   2. a page switch only re-renders layerTable on a later frame, so the
--      dispatch must wait for that frame to pass.
-- All delays are computed up front so runStages can tell whether the request
-- has to be answered from a timer.
local function buildStateMachine(payload, harness, warnings)
  local settleMs = tonumber(payload.settleMs) or 0
  if settleMs < 0 then settleMs = 0 end
  if settleMs > MAX_SETTLE_MS then
    settleMs = MAX_SETTLE_MS
    warnings[#warnings + 1] = "settleMs capped at " .. tostring(MAX_SETTLE_MS) .. "ms"
  end

  local UI = harness.UI
  local editor = UI.editor or {}
  local books = storeValue(editor.bookStore)

  local needsBook = payload.book ~= nil and (editor.currentBook or UI.book) ~= payload.book
  local needsPage = payload.page ~= nil and (UI.page or editor.currentPage) ~= payload.page

  if books == nil and (payload.book ~= nil or payload.page ~= nil) then
    return nil, {
      success = false,
      channel = payload.channel,
      layer = payload.layer,
      error = "app not selected; refusing to trigger the folder picker (run GET /app first)",
    }
  end

  local stages = {}

  if needsBook then
    stages[#stages + 1] = {
      delayBefore = 0,
      fn = function()
        harness.bookTable.commandHandler({book = payload.book}, nil, true)
        warnings[#warnings + 1] = "book selected: " .. tostring(payload.book)
      end,
    }
  end

  if needsPage then
    stages[#stages + 1] = {
      delayBefore = needsBook and BOOK_SETTLE_MS or 0,
      fn = function()
        harness.pageTable.commandHandler({page = payload.page}, nil, true)
        if harness.selectors and harness.selectors.componentSelector then
          pcall(function()
            harness.selectors.componentSelector:show()
            harness.selectors.componentSelector:onClick(true, "layerTable")
          end)
        end
        warnings[#warnings + 1] = "page selected: " .. tostring(payload.page)
      end,
    }
  end

  local dispatchObj = nil
  local dispatchResult = nil

  local dispatchDelay = 0
  if needsPage then
    dispatchDelay = PAGE_SETTLE_MS
  elseif needsBook then
    dispatchDelay = BOOK_SETTLE_MS
  end

  stages[#stages + 1] = {
    delayBefore = dispatchDelay,
    fn = function()
      local result, obj = performDispatch(payload, harness, warnings)
      dispatchResult = result
      dispatchObj = obj
      return result
    end,
  }

  if needsBook or needsPage then
    warnings[#warnings + 1] = "book/page selection applied before dispatch (delays: "
      .. tostring(BOOK_SETTLE_MS) .. "ms book, " .. tostring(PAGE_SETTLE_MS) .. "ms page)"
  end

  if settleMs > 0 then
    stages[#stages + 1] = {
      delayBefore = settleMs,
      fn = function()
        warnings[#warnings + 1] = "settleMs " .. tostring(settleMs) .. "ms applied before reading state"
        if dispatchResult then
          dispatchResult.stateAfter = sampleState(dispatchObj)
        end
        if payload.page ~= nil and UI.page ~= payload.page then
          warnings[#warnings + 1] =
            "page selection did not stick (UI.page is " .. tostring(UI.page) .. "); the request may need a retry"
        end
        return dispatchResult
      end,
    }
  elseif payload.page ~= nil and UI.page ~= payload.page then
    warnings[#warnings + 1] =
      "page selection did not stick (UI.page is " .. tostring(UI.page) .. "); retry the request"
  end

  return stages, nil
end

local function runStages(stages, response, warnings)
  local hasDelay = false
  for i = 1, #stages do
    if (tonumber(stages[i].delayBefore) or 0) > 0 then
      hasDelay = true
      break
    end
  end

  if not hasDelay or response == nil then
    local result
    for i = 1, #stages do
      result = stages[i].fn()
    end
    return result
  end

  markDeferred(response)

  local function fail(err)
    writeResponse(response, {
      success = false,
      error = tostring(err),
      warnings = warnings,
    })
  end

  local function step(index)
    local stage = stages[index]
    if stage == nil then
      return
    end
    local ms = tonumber(stage.delayBefore) or 0
    local function run()
      local ok, result = pcall(stage.fn)
      if not ok then
        fail(result)
        return
      end
      if index >= #stages then
        writeResponse(response, result)
        return
      end
      step(index + 1)
    end
    if ms > 0 and schedule(ms, run) then
      return
    end
    run()
  end

  step(1)
  return nil
end

function M.dispatchEvent(payload, harness)
  local warnings = {}
  local validation = validate(payload)
  if validation then
    return validation
  end
  return performDispatch(payload, harness, warnings)
end

function M.dispatch(payload, harness, response)
  local warnings = {}
  local validation = validate(payload)
  if validation then
    return validation
  end
  local stages, err = buildStateMachine(payload, harness, warnings)
  if err then
    return err
  end
  return runStages(stages, response, warnings)
end

local function runSequence(payload, harness, response)
  local events = payload.events
  local stepMs = tonumber(payload.stepMs) or 0
  if stepMs < 0 then stepMs = 0 end
  if stepMs > MAX_STEP_MS then
    stepMs = MAX_STEP_MS
  end

  local UI = harness.UI
  local editor = UI.editor or {}
  local books = storeValue(editor.bookStore)

  local warnings = {}
  local results = {}
  local failed = false
  local holdAlt = false
  local holdControl = false

  for i = 1, #events do
    local event = events[i]
    if type(event) == "table" then
      if event.book ~= nil or event.page ~= nil then
        if books == nil then
          return {
            success = false,
            error = "app not selected; refusing to trigger the folder picker (run GET /app first)",
            warnings = warnings,
          }
        end
        break
      end
    end
  end

  for i = 1, #events do
    local channel = type(events[i]) == "table" and events[i].channel or nil
    if channel == "control" then
      holdControl = true
    elseif channel == "alt" then
      holdAlt = true
    end
  end

  local tableObj = harness.layerTable
  local prevAlt = tableObj and tableObj.altDown
  local prevCtrl = tableObj and tableObj.controlDown

  local function restoreModifiers()
    if tableObj then
      tableObj.altDown = prevAlt
      tableObj.controlDown = prevCtrl
    end
  end

  local function finish()
    local first = results[1] or {}
    local last = results[#results] or {}
    local message = nil
    for i = 1, #results do
      if not results[i].success then
        message = results[i].error
        break
      end
    end
    return {
      success = not failed,
      eventCount = #results,
      requestedCount = #events,
      stepMs = stepMs,
      stateBefore = first.stateBefore,
      stateAfter = last.stateAfter,
      events = results,
      warnings = warnings,
      error = message,
    }
  end

  -- Build one flat stage list: for every event, optional book/page selection
  -- first, then the dispatch, with stepMs between events. This is the same
  -- ordering rule the single dispatch uses (SPEC 3.4), and it keeps the whole
  -- sequence off the render thread for only one stage at a time.
  local stages = {}

  -- Mirror the single-dispatch ordering (SPEC 3.4) per event, tracking the
  -- predicted book/page locally so each delay is known when the stage is built.
  local predictedBook = editor.currentBook or UI.book
  local predictedPage = UI.page or editor.currentPage

  for i = 1, #events do
    local event = events[i]
    local waitBeforeNext = (i > 1) and stepMs or 0

    if event.book ~= nil and predictedBook ~= event.book then
      predictedBook = event.book
      stages[#stages + 1] = {
        delayBefore = waitBeforeNext,
        fn = function()
          harness.bookTable.commandHandler({book = event.book}, nil, true)
          warnings[#warnings + 1] = "book selected: " .. tostring(event.book)
        end,
      }
      waitBeforeNext = BOOK_SETTLE_MS
    end

    if event.page ~= nil and predictedPage ~= event.page then
      predictedPage = event.page
      stages[#stages + 1] = {
        delayBefore = waitBeforeNext,
        fn = function()
          harness.pageTable.commandHandler({page = event.page}, nil, true)
          if harness.selectors and harness.selectors.componentSelector then
            pcall(function()
              harness.selectors.componentSelector:show()
              harness.selectors.componentSelector:onClick(true, "layerTable")
            end)
          end
          warnings[#warnings + 1] = "page selected: " .. tostring(event.page)
        end,
      }
      waitBeforeNext = PAGE_SETTLE_MS
    end

    stages[#stages + 1] = {
      delayBefore = waitBeforeNext,
      fn = function()
        if failed then
          return nil
        end
        local stepWarnings = {}
        local result
        local validation = validate(event)
        if validation then
          result = validation
        else
          if event.settleMs ~= nil then
            stepWarnings[#stepWarnings + 1] = "per-event settleMs is ignored inside a sequence; use stepMs"
          end
          local ctx = {
            holdAlt = holdAlt,
            holdControl = holdControl,
            keepModifiers = true,
          }
          result = performDispatch(event, harness, stepWarnings, ctx)
        end
        result.warnings = stepWarnings
        results[#results + 1] = result
        if not result.success then
          failed = true
        end
        return result
      end,
    }
  end

  local hasDelay = false
  for i = 1, #stages do
    if (tonumber(stages[i].delayBefore) or 0) > 0 then
      hasDelay = true
      break
    end
  end

  if not hasDelay or response == nil then
    for i = 1, #stages do
      stages[i].fn()
      if failed then
        break
      end
    end
    local value = finish()
    restoreModifiers()
    return value
  end

  markDeferred(response)
  warnings[#warnings + 1] = "sequence steps spread across frames with stepMs=" .. tostring(stepMs)

  local function step(index)
    local stage = stages[index]
    if stage == nil or failed then
      local value = finish()
      restoreModifiers()
      writeResponse(response, value)
      return
    end
    local ms = tonumber(stage.delayBefore) or 0
    local function run()
      local ok, err = pcall(stage.fn)
      if not ok then
        failed = true
        warnings[#warnings + 1] = "sequence stage failed: " .. tostring(err)
      end
      step(index + 1)
    end
    if ms > 0 and schedule(ms, run) then
      return
    end
    run()
  end

  step(1)
  return nil
end

function M.sequence(payload, harness, response)
  if type(payload) ~= "table" then
    return {success = false, error = "Invalid JSON body"}
  end
  local events = payload.events
  if type(events) ~= "table" then
    return {success = false, error = "events array is required"}
  end
  if #events == 0 then
    return {success = false, error = "events array is empty"}
  end
  if #events > MAX_EVENTS then
    return {success = false, error = "too many events (max " .. tostring(MAX_EVENTS) .. ")"}
  end
  return runSequence(payload, harness, response)
end

local function encodeResult(result)
  if type(result) ~= "table" then
    result = {success = false, error = "interaction produced no result"}
  end
  local ok, body = pcall(json.encode, result)
  if ok and type(body) == "string" then
    return body
  end
  return json.encode({success = false, error = "failed to encode the interaction result"})
end

function M.handlePost(data, request, parsers, harness, action, response)
  if harness == nil or harness.UI == nil then
    return json.encode({success = false, error = "editor UI is not available"})
  end

  local payload
  if type(data) == "table" then
    payload = data
  else
    payload = helper.parseRequestJson(data, request, parsers)
  end
  if type(payload) ~= "table" then
    return json.encode({success = false, error = "Invalid JSON body; send Content-Type: application/json"})
  end

  if action == "dispatch" then
    local result = M.dispatch(payload, harness, response)
    if response and response._deferred then
      return nil
    end
    return encodeResult(result)
  end

  if action == "sequence" then
    local result = M.sequence(payload, harness, response)
    if response and response._deferred then
      return nil
    end
    return encodeResult(result)
  end

  return json.encode({
    success = false,
    error = "unknown interaction action: " .. tostring(action) .. " (expected dispatch or sequence)",
  })
end

M.waitMs = waitMs

return M
