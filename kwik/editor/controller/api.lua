-- kwik.editor.controller.api — the in-process editor controller
-- (docs/EDITOR.md §4, the plugin implementation of the same contract as
-- kwik5-CLI's lib/editor_controller.lua).
--
-- This is an ADAPTER over the existing engine, not a second one. The editor
-- already has exactly one selection engine: `server.controller.interactionManager`,
-- which exports `dispatchEvent(payload, harness)`, `dispatch(payload, harness,
-- response)` and `sequence(payload, harness, response)`. A call with
-- `response == nil` runs synchronously, so the panel and `runTest` can drive a
-- selection without an HTTP server. `select`/`right-click`/`interact`/`sequence`
-- build a small `harness` from `ctx` and delegate to those exports, so there is
-- one code path for a pointer event and one for a page switch.
--
-- Contract (docs/EDITOR.md §4.2/§4.4/§4.6):
--
--   * `attach(ctx)` returns an independent instance. No module globals, no
--     `init`-then-hope.
--   * `ctx = { selectors, UI, bookTable, pageTable, layerTable }` — the same five
--     objects `runServer`/`runTest` pass to the engine.
--   * every call returns `{ ok = true, cmd = "<noun>[.<verb>]", changed,
--     target, data, warnings }` or raises `{ kwikError = true, code, message,
--     hint }` (SPEC.md §13). A miss is code 3, a usage error 1, a live/closed
--     session 4 — `find` is the one non-raising ask.
--   * reads touch the editor tables structurally (`obj.layer`/`obj.class`/
--     `obj.parentObj`), never `obj.text`; a layer's address is
--     `editor.util.getLayerPath(row)`, never `UI.editor.currentLayer` (which is
--     bare for a nested layer and full for its class, SPEC_interaction_endpoint §9.3).
--   * nothing here prints, and it owns no timers. A live row is synchronous
--     in-process; `await` is therefore a no-op that returns the handle.

local current = ...
local parent, root, M = newModule(current)

local interactionManager = require(kwikGlobal.ROOT.."server.controller.interactionManager")
local util = require(kwikGlobal.ROOT.."editor.util")
local buttons = require(kwikGlobal.ROOT.."editor.parts.buttons")

local Instance = {}
Instance.__index = Instance

-- ---------------------------------------------------------------------------
-- channels and tables (the sets interactionManager accepts, SPEC §1.1 / §9.0)
-- ---------------------------------------------------------------------------

-- `select` is one stimulus at three modifier settings; the row table is the
-- same for all three.
local SELECT_CHANNELS = { select = true, alt = true, control = true }

-- every channel the dispatch route accepts; `interact` validates against this
local CHANNELS = {
  tap = true, touch = true, swipe = true, accelerometer = true, release = true,
  select = true, alt = true, control = true, rightClick = true,
}

-- the editor tables interactionManager resolves; anything else is unknown
local EDITOR_TABLES = {
  layerTable = true, bookTable = true, pageTable = true, assetTable = true,
  variableTable = true, timerTable = true, groupTable = true,
}

-- ---------------------------------------------------------------------------
-- results and errors (docs/EDITOR.md §4.4)
-- ---------------------------------------------------------------------------

-- fail raises the repo's structured error; `find` catches it and turns it into
-- the one non-raising `(nil, err)`.
local function fail(code, message, hint)
  error({ kwikError = true, code = code, message = message, hint = hint })
end

local function sorted_names(set)
  local out = {}
  for name in pairs(set) do
    out[#out + 1] = name
  end
  table.sort(out)
  return table.concat(out, ", ")
end

-- The engine reports failures in its own vocabulary (`success = false, error =
-- "…"`). A missing row/table is 3; a malformed request (a channel that is not
-- one, a required field that is absent) is 1.
local function code_for_error(message)
  local text = tostring(message or ""):lower()
  if text:find("app not selected", 1, true) then
    return 3
  end
  if text:find("unsupported channel", 1, true)
    or text:find("unknown table", 1, true)
    or text:find("is required", 1, true)
    or text:find("events array", 1, true)
    or text:find("too many events", 1, true)
    or text:find("invalid ", 1, true) then
    return 1
  end
  return 3
end

local function context(instance, live)
  if instance.closed then
    if live then
      fail(4, "the live editor session is closed",
        "Editor.attach(ctx) returns a fresh instance")
    end
    fail(3, "the editor session is closed",
      "Editor.attach(ctx) returns a fresh instance")
  end
  if type(instance.UI) ~= "table" then
    fail(3, "editor UI is not available",
      "attach(ctx) needs ctx.UI (the ApplicationUI)")
  end
  return {
    selectors = instance.selectors,
    UI = instance.UI,
    bookTable = instance.bookTable,
    pageTable = instance.pageTable,
    layerTable = instance.layerTable,
  }
end

-- The harness is the exact table interactionManager expects (docs/EDITOR.md
-- §2, Appendix A): the five objects, no more.
local function harness(instance)
  local ctx = context(instance, true)
  return {
    selectors = ctx.selectors,
    UI = ctx.UI,
    bookTable = ctx.bookTable,
    pageTable = ctx.pageTable,
    layerTable = ctx.layerTable,
  }
end

-- live_result wraps an interactionManager body in the controller's result
-- shape. The endpoint body is passed through as `data` (docs/EDITOR.md §4.6,
-- §7 "the protocol never invents a third dialect").
local function live_result(cmd, target, result)
  if type(result) ~= "table" then
    fail(4, "the interaction engine returned no result",
      "interactionManager produced " .. type(result))
  end
  if result.success == false then
    fail(code_for_error(result.error), tostring(result.error or "interaction dispatch failed"),
      "the interaction engine rejected the " .. cmd)
  end
  local warnings = {}
  for _, message in ipairs(result.warnings or {}) do
    warnings[#warnings + 1] = tostring(message)
  end
  return {
    ok = true,
    cmd = cmd,
    changed = false,
    target = target,
    data = result,
    warnings = warnings,
  }
end

-- ---------------------------------------------------------------------------
-- addressing (docs/EDITOR.md §4.3)
-- ---------------------------------------------------------------------------

local function split_path(layer)
  local out = {}
  for segment in tostring(layer):gmatch("[^/]+") do
    out[#out + 1] = segment
  end
  return out
end

local function address(target, table_name)
  target = target or {}
  return {
    book = target.book,
    page = target.page,
    layer = target.layer,
    class = target.class,
    table = table_name,
  }
end

-- findLayerRow resolves a scene path to a layerTable row with findObj, which
-- walks nested `childEntries` for the slash form. It never matches `obj.text`,
-- so the tree glyphs cannot leak into an address.
local function find_layer_row(ctx, layer)
  local tableObj = ctx.layerTable
  if tableObj == nil or tableObj.objs == nil then
    fail(3, "table not loaded: layerTable", "open the page's layer list first")
  end
  if type(tableObj.findObj) ~= "function" then
    fail(3, "layerTable.findObj is not available",
      "the editor's layer table is not initialized")
  end
  return tableObj.findObj(tableObj.objs, split_path(layer), 1)
end

local function class_names(row)
  local out = {}
  if row.classEntries then
    for i = 1, #row.classEntries do
      out[#out + 1] = row.classEntries[i].class
    end
  end
  return out
end

-- assert_known_class guards `getClassModule`, which falls back to a generic
-- tool for an unknown class (editor/index.lua:91-93): a typo must raise 3, not
-- silently open the wrong editor.
local function assert_known_class(ctx, class)
  local editor = ctx.UI and ctx.UI.editor
  local map = editor and editor.classMap
  if type(map) ~= "table" then
    return
  end
  if map[tostring(class):lower()] == nil then
    fail(3, "unknown class: " .. tostring(class),
      "known classes: " .. sorted_names(map))
  end
end

local function class_tool(ctx, class)
  local editor = ctx.UI and ctx.UI.editor
  local map = editor and editor.classMap
  if type(map) ~= "table" then
    return nil
  end
  return map[tostring(class):lower()]
end

-- resolveClassRow resolves a class child of a layer row, falling back to the
-- row's own `classEntries` when findClassObj is absent.
local function resolve_class_row(ctx, row, class)
  local classRow
  if type(ctx.layerTable.findClassObj) == "function" then
    classRow = ctx.layerTable.findClassObj(row, class)
  end
  if classRow == nil and row.classEntries then
    for i = 1, #row.classEntries do
      if row.classEntries[i].class == class then
        classRow = row.classEntries[i]
        break
      end
    end
  end
  if classRow ~= nil then
    return classRow
  end
  assert_known_class(ctx, class)
  fail(3, "class '" .. tostring(class) .. "' is not on layer '" .. util.getLayerPath(row) .. "'",
    "the layer's classes are: " .. table.concat(class_names(row), ", "))
end

-- row_data is the structural view of a row. `path` is the address; `obj.text`
-- (the tree glyph) is deliberately not read.
local function row_data(row)
  return {
    layer = row.layer,
    class = row.class or "",
    path = util.getLayerPath(row),
    parent = row.parentObj and util.getLayerPath(row.parentObj) or nil,
    isSelected = row.isSelected == true,
    shapedWith = row.shapedWith,
    classes = class_names(row),
    isIndex = row.isIndex == true,
  }
end

-- ---------------------------------------------------------------------------
-- list / get / find (inspect; the editor tables, not a project tree)
-- ---------------------------------------------------------------------------

local function rows_of(tableObj, name)
  if tableObj == nil or tableObj.objs == nil then
    fail(3, "table not loaded: " .. name, "open the " .. name .. " first")
  end
  return tableObj.objs
end

local function count_rows(tableObj)
  if tableObj == nil or tableObj.objs == nil then
    return nil
  end
  return #tableObj.objs
end

function Instance:state()
  local ctx = context(self, false)
  local editor = ctx.UI.editor or {}
  local selection = ctx.layerTable and ctx.layerTable.selection
  local selectionPath = selection and util.getLayerPath(selection) or nil
  local data = {
    book = ctx.UI.book,
    page = ctx.UI.page,
    books = count_rows(ctx.bookTable),
    pages = count_rows(ctx.pageTable),
    layers = count_rows(ctx.layerTable),
    selection = {
      book = editor.currentBook or ctx.UI.book,
      page = editor.currentPage or ctx.UI.page,
      layer = selectionPath,
      class = editor.currentClass or "",
      -- the editor's own spelling, kept for display only: it is bare for a
      -- nested layer and full for its class, so it is never an address
      -- (SPEC_interaction_endpoint.md §9.3)
      editorLayer = editor.currentLayer or "",
    },
    contextMenu = buttons.contextMenuOptions and buttons.contextMenuOptions.layer or nil,
  }
  return {
    ok = true,
    cmd = "state",
    changed = false,
    target = { book = ctx.UI.book, page = ctx.UI.page, layer = selectionPath },
    data = data,
    warnings = {},
  }
end

function Instance:list(noun, target)
  local ctx = context(self, false)
  local items = {}
  if noun == "book" then
    local rows = rows_of(ctx.bookTable, "bookTable")
    for i = 1, #rows do
      items[#items + 1] = {
        book = rows[i].book,
        index = rows[i].index,
        focused = ctx.bookTable.focusTarget == rows[i].book,
      }
    end
  elseif noun == "page" then
    local rows = rows_of(ctx.pageTable, "pageTable")
    for i = 1, #rows do
      items[#items + 1] = {
        page = rows[i].page,
        index = rows[i].index,
        focused = ctx.pageTable.focusTarget == rows[i].page,
      }
    end
  elseif noun == "layer" then
    local rows = rows_of(ctx.layerTable, "layerTable")
    for i = 1, #rows do
      items[#items + 1] = row_data(rows[i])
    end
  else
    fail(1, "unknown editor noun " .. tostring(noun),
      "this adapter lists book, page and layer")
  end
  return {
    ok = true,
    cmd = noun .. ".list",
    changed = false,
    target = address(target),
    data = { noun = noun, items = items, count = #items },
    warnings = {},
  }
end

function Instance:get(target, opts)
  local ctx = context(self, false)
  target = target or {}
  if target.command then
    fail(1, "there is no command get in the catalog",
      "use the CLI's `command list` / `command diff`")
  elseif target.asset then
    fail(1, "asset get is not available in-process",
      "assets are a CLI read (`asset show`); attach(ctx) injects no asset table")
  end
  if target.layer == nil or target.layer == "" then
    fail(1, "get needs a layer (or class) in the target",
      'for example: ed:get{ layer = "readMe/en" }')
  end

  local row = find_layer_row(ctx, target.layer)
  if row == nil then
    fail(3, "layer not found: " .. tostring(target.layer),
      "list the page's layers, or check the name")
  end

  local data = row_data(row)
  local verb = "layer.get"
  if target.class ~= nil and target.class ~= "" then
    local classRow = resolve_class_row(ctx, row, target.class)
    data.class = classRow.class
    data.path = util.getLayerPath(classRow)
    data.isClass = true
    data.tool = class_tool(ctx, target.class)
    verb = "class.get"
  end

  return {
    ok = true,
    cmd = verb,
    changed = false,
    target = address(target),
    data = data,
    warnings = {},
  }
end

-- find is the one non-raising ask (docs/EDITOR.md §4.2.3): a result, or
-- `nil` plus `{ code, message }`.
function Instance:find(target)
  local ok, resultOrErr = pcall(function()
    return self:get(target)
  end)
  if ok then
    return resultOrErr
  end
  if type(resultOrErr) == "table" and resultOrErr.kwikError then
    return nil, {
      code = resultOrErr.code,
      message = resultOrErr.message,
      hint = resultOrErr.hint,
    }
  end
  return nil, { code = 10, message = tostring(resultOrErr), hint = "unexpected error in find" }
end

-- ---------------------------------------------------------------------------
-- per-call editor state (interactionManager.dispatchEditor's pattern)
-- ---------------------------------------------------------------------------

-- `altDown`, `controlDown`, `buttons.isLoaded` and `buttons.contextMenuOptions`
-- are read at call time from shared singletons, so an operation that touches
-- the tables itself saves and restores them. The delegated select/right-click
-- do this inside interactionManager; restoring `contextMenuOptions` after a
-- right-click there would erase the menu it just opened, so only the direct
-- book/page selection is wrapped.
local function editor_state_snapshot(ctx)
  return {
    altDown = ctx.layerTable and ctx.layerTable.altDown,
    controlDown = ctx.layerTable and ctx.layerTable.controlDown,
    isLoaded = buttons.isLoaded,
    contextMenuOptions = buttons.contextMenuOptions,
  }
end

local function editor_state_restore(ctx, snapshot)
  if ctx.layerTable then
    ctx.layerTable.altDown = snapshot.altDown
    ctx.layerTable.controlDown = snapshot.controlDown
  end
  buttons.isLoaded = snapshot.isLoaded
  buttons.contextMenuOptions = snapshot.contextMenuOptions
end

-- ---------------------------------------------------------------------------
-- select / right-click / interact (delegates to interactionManager)
-- ---------------------------------------------------------------------------

local function assert_channel(channel, set, cmd)
  if channel == nil or not set[channel] then
    fail(1, "unknown channel " .. tostring(channel) .. " for " .. cmd,
      "one of: " .. sorted_names(set))
  end
end

local function assert_table(name)
  if name == nil or not EDITOR_TABLES[name] then
    fail(1, "unknown table " .. tostring(name),
      "one of: " .. sorted_names(EDITOR_TABLES))
  end
end

-- dispatch_payload is the request shape `kwik interact` sends (SPEC §3.2): the
-- fields that decide the route, plus the channel's own fields.
local function dispatch_payload(target, channel, table_name, opts)
  local payload = { layer = target.layer, channel = channel }
  if target.book ~= nil then payload.book = target.book end
  if target.page ~= nil then payload.page = target.page end
  if target.class ~= nil then payload.class = target.class end
  if table_name ~= nil then payload.table = table_name end

  opts = opts or {}
  local passthrough = { "numTaps", "phase", "x", "y", "deltaX", "deltaY", "direction", "id", "target", "settleMs" }
  for i = 1, #passthrough do
    local key = passthrough[i]
    if opts[key] ~= nil then
      payload[key] = opts[key]
    end
  end
  return payload
end

local function select_channel(opts)
  opts = opts or {}
  if opts.alt and opts.control then
    fail(1, "select takes alt or control, not both",
      "ed:select(target, { alt = true }) or ed:select(target, { control = true })")
  end
  if opts.alt then
    return "alt"
  end
  if opts.control then
    return "control"
  end
  return opts.channel or "select"
end

function Instance:select(target, opts)
  target = target or {}
  if target.layer == nil or target.layer == "" then
    fail(1, "select needs the layer (or row) to select",
      'ed:select{ layer = "readMe/en" }')
  end
  local channel = select_channel(opts)
  assert_channel(channel, SELECT_CHANNELS, "select")
  local table_name = (opts and opts.table) or "layerTable"
  assert_table(table_name)

  local payload = dispatch_payload(target, channel, table_name, opts)
  local result = interactionManager.dispatch(payload, harness(self))
  return live_result("select", address(target, table_name), result)
end

function Instance:rightClick(target, opts)
  target = target or {}
  if target.layer == nil or target.layer == "" then
    fail(1, "right-click needs the layer (or row) to right-click",
      'ed:rightClick{ layer = "bg" }')
  end
  local table_name = (opts and opts.table) or "layerTable"
  assert_table(table_name)

  local payload = dispatch_payload(target, "rightClick", table_name, opts)
  local result = interactionManager.dispatch(payload, harness(self))
  return live_result("right-click", address(target, table_name), result)
end

function Instance:interact(payload)
  if type(payload) ~= "table" then
    fail(1, "interact needs a request payload",
      'ed:interact{ layer = "bg", channel = "tap" }')
  end
  if payload.events ~= nil then
    return self:sequence(payload)
  end
  assert_channel(payload.channel, CHANNELS, "interact")
  if payload.table ~= nil then
    assert_table(payload.table)
  end
  if payload.layer == nil or payload.layer == "" then
    fail(1, "interact needs a layer (or a book/page in the payload)",
      'ed:interact{ layer = "bg", channel = "tap" }')
  end
  local result = interactionManager.dispatch(payload, harness(self))
  return live_result("interact", address(payload, payload.table), result)
end

-- sequence is the ordered form (SPEC §3.6): `{ events = { ... }, stepMs = ... }`.
function Instance:sequence(payload)
  if type(payload) ~= "table" or type(payload.events) ~= "table" then
    fail(1, "sequence needs an events array",
      'ed:sequence{ events = { { layer = "bg", channel = "tap" } } }')
  end
  local result = interactionManager.sequence(payload, harness(self))
  return live_result("sequence", {}, result)
end

-- ---------------------------------------------------------------------------
-- select-book / select-page (the page/book switching engine, SPEC §9.6)
-- ---------------------------------------------------------------------------

local function ensure_row(rows, field, name, kind)
  if rows == nil then
    return false
  end
  for i = 1, #rows do
    if rows[i][field] == name then
      return true
    end
  end
  fail(3, kind .. " not found: " .. tostring(name),
    "list the " .. kind .. "s, or check the name")
end

-- selectBook mirrors interactionManager's book stage
-- (`harness.bookTable.commandHandler({book = ...}, nil, true)`,
-- interactionManager.lua:643). Test/helper.lua's selectBook only *finds* the
-- row (Appendix B.4); it is not copied.
function Instance:selectBook(name, opts)
  if name == nil or name == "" then
    fail(1, "select-book needs a book name", 'ed:selectBook("MyBook")')
  end
  local ctx = context(self, true)
  local warnings = {}
  if ensure_row(ctx.bookTable and ctx.bookTable.objs, "book", name, "book") == false then
    warnings[#warnings + 1] = "bookTable is not loaded; the book selection is unverified"
  end

  local snapshot = editor_state_snapshot(ctx)
  local ok, err = pcall(function()
    ctx.bookTable.commandHandler({ book = name }, nil, true)
  end)
  editor_state_restore(ctx, snapshot)
  if not ok then
    fail(3, "selecting book '" .. tostring(name) .. "' failed: " .. tostring(err),
      "bookTable.commandHandler raised")
  end
  -- the switch is a deferred scene transition; UI.book is stale immediately after
  -- (SPEC_interaction_endpoint.md §9.6). Say so, like the engine does for a page.
  if ctx.UI.book ~= name then
    warnings[#warnings + 1] = "book selection did not stick (UI.book is "
      .. tostring(ctx.UI.book) .. "); retry the request"
  end

  return {
    ok = true,
    cmd = "select-book",
    changed = false,
    target = { book = name },
    data = { book = name, table = "bookTable" },
    warnings = warnings,
  }
end

-- selectPage mirrors interactionManager's page stage
-- (interactionManager.lua:654-663): the pageTable commandHandler, then the
-- component selector is refreshed onto the layer table. pageTable rows carry
-- `tap`, not `touch`, but the commandHandler is called directly so the row
-- method does not matter here.
function Instance:selectPage(name, opts)
  if name == nil or name == "" then
    fail(1, "select-page needs a page name", 'ed:selectPage("landscape")')
  end
  local ctx = context(self, true)
  local warnings = {}
  if ensure_row(ctx.pageTable and ctx.pageTable.objs, "page", name, "page") == false then
    warnings[#warnings + 1] = "pageTable is not loaded; the page selection is unverified"
  end

  local snapshot = editor_state_snapshot(ctx)
  local ok, err = pcall(function()
    ctx.pageTable.commandHandler({ page = name }, nil, true)
    if ctx.selectors and ctx.selectors.componentSelector then
      ctx.selectors.componentSelector:show()
      ctx.selectors.componentSelector:onClick(true, "layerTable")
    end
  end)
  editor_state_restore(ctx, snapshot)
  if not ok then
    fail(3, "selecting page '" .. tostring(name) .. "' failed: " .. tostring(err),
      "pageTable.commandHandler raised")
  end
  -- same deferred-transition warning the engine emits (interactionManager.lua:707)
  if ctx.UI.page ~= name then
    warnings[#warnings + 1] = "page selection did not stick (UI.page is "
      .. tostring(ctx.UI.page) .. "); retry the request"
  end

  return {
    ok = true,
    cmd = "select-page",
    changed = false,
    target = { book = ctx.UI.book, page = name },
    data = { book = ctx.UI.book, page = name, table = "pageTable" },
    warnings = warnings,
  }
end

-- ---------------------------------------------------------------------------
-- screenshot (in-process; never base64)
-- ---------------------------------------------------------------------------

-- The capture body is the server route's (server/index.lua:217-258):
-- captureScreen -> display.save -> a temp PNG. `--out`/route handling stays
-- with the caller; this returns the path only.
function Instance:screenshot(opts)
  context(self, true)
  opts = opts or {}
  local filename = opts.filename or opts.name or "kwik-screenshot.png"

  if type(display) ~= "table" or type(display.captureScreen) ~= "function" then
    fail(4, "display.captureScreen is not available",
      "screenshot needs the Simulator's display library")
  end

  local path
  local ok, err = pcall(function()
    local snapshot = display.captureScreen(false)
    if snapshot == nil then
      error("display.captureScreen returned nil")
    end
    display.save(snapshot, { filename = filename, baseDir = system.TemporaryDirectory })
    snapshot:removeSelf()
    path = system.pathForFile(filename, system.TemporaryDirectory)
  end)
  if not ok then
    fail(3, "screenshot failed: " .. tostring(err),
      "display.captureScreen/display.save raised")
  end
  if path == nil then
    fail(3, "screenshot was not written",
      "system.pathForFile returned nil for " .. filename)
  end

  return {
    ok = true,
    cmd = "screenshot",
    changed = false,
    target = {},
    data = { path = path, filename = filename },
    warnings = {},
  }
end

-- ---------------------------------------------------------------------------
-- await
-- ---------------------------------------------------------------------------

-- In-process the engine runs synchronously with `response == nil`, so a live
-- row's handle *is* its result: there is nothing to settle and no bare sleep.
-- The timeout is accepted for call-site compatibility and ignored.
function Instance:await(handle, timeout)
  if type(handle) ~= "table" then
    fail(1, "await needs the handle select/right-click returned",
      "in-process the dispatch is synchronous; await is not a sleep")
  end
  return handle
end

-- ---------------------------------------------------------------------------
-- dispatch and lifecycle (docs/EDITOR.md §4.1, §4.6)
-- ---------------------------------------------------------------------------

local CATALOG = {
  state = { verbs = {} },
  book = { default = "list", verbs = { list = true } },
  page = { default = "list", verbs = { list = true } },
  layer = { default = "list", verbs = { list = true, get = true } },
  class = { default = "get", verbs = { get = true } },
  select = { verbs = {} },
  ["select-book"] = { verbs = {} },
  ["select-page"] = { verbs = {} },
  ["right-click"] = { verbs = {} },
  interact = { verbs = {} },
  sequence = { verbs = {} },
  screenshot = { verbs = {} },
}

local function route(cmd)
  local noun = cmd.noun
  local entry = type(noun) == "string" and CATALOG[noun] or nil
  if not entry then
    fail(1, "unknown editor noun " .. tostring(noun),
      "known nouns: " .. sorted_names(CATALOG))
  end
  local verb = cmd.verb
  if verb == nil or verb == "" then
    verb = entry.default
  end
  if verb ~= nil and not entry.verbs[verb] then
    fail(1, "unknown editor command " .. noun .. "." .. tostring(verb),
      "known verbs: " .. sorted_names(entry.verbs))
  end
  return verb and (noun .. "." .. verb) or noun
end

function Instance:dispatch(cmd)
  if type(cmd) ~= "table" then
    fail(1, "dispatch needs a command table", 'dispatch{ noun = "state" }')
  end
  local key = route(cmd)
  local target = cmd.target or {}
  local flags = cmd.flags
  local result
  if key == "state" then
    result = self:state()
  elseif key == "book.list" then
    result = self:list("book", target)
  elseif key == "page.list" then
    result = self:list("page", target)
  elseif key == "layer.list" then
    result = self:list("layer", target)
  elseif key == "layer.get" or key == "class.get" then
    result = self:get(target, flags)
  elseif key == "select" then
    result = self:select(target, flags)
  elseif key == "select-book" then
    result = self:selectBook(target.book, flags)
  elseif key == "select-page" then
    result = self:selectPage(target.page, flags)
  elseif key == "right-click" then
    result = self:rightClick(target, flags)
  elseif key == "interact" then
    result = self:interact(cmd.args or target)
  elseif key == "sequence" then
    result = self:sequence(cmd.args or target)
  elseif key == "screenshot" then
    result = self:screenshot(flags)
  else
    fail(1, "unknown editor command " .. key, "this row has no in-process handler")
  end
  result.cmd = key
  return result
end

function Instance:close()
  self.closed = true
end

function M.attach(ctx)
  if type(ctx) ~= "table" then
    fail(1, "Editor.attach needs a context",
      "Editor.attach{ selectors = ..., UI = ..., bookTable = ..., pageTable = ..., layerTable = ... }")
  end
  if type(ctx.UI) ~= "table" then
    fail(1, "Editor.attach needs ctx.UI",
      "the controller drives the ApplicationUI; pass ctx.UI = UI")
  end
  return setmetatable({
    selectors = ctx.selectors,
    UI = ctx.UI,
    bookTable = ctx.bookTable,
    pageTable = ctx.pageTable,
    layerTable = ctx.layerTable,
    timeout = ctx.timeout,
    closed = false,
  }, Instance)
end

return M
