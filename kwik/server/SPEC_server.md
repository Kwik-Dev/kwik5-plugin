# Kwik Server Spec

Specification of the HTTP server under `kwik/server` for extending and
customizing it. Written against the files as they exist; every claim below was
read from source, and file:line references are given for the load-bearing ones.

Note on paths: everything here lives in the `kwik5-plugin` repository. In this
sample-books repo `Solar2D/lua_modules/kwiksher` is a symlink to
`../../../kwik5-plugin`, so edits to `kwik/server/*` are edits in
`kwik5-plugin`, a separate git repo on branch `develop`.

---

## 1. What it is

A tiny HTTP/1.1 server built on LuaSocket, embedded in the Solar2D simulator.
It lets you drive the Kwik editor over HTTP: read the project tree, select
books/pages/layers, read and write layer props, and save layouts. It serves a
React "Image Layout Editor" single-page app, and it implements an ad-hoc
"hprint" endpoint so a Jupyter/xeus Lua kernel can evaluate Lua inside the live
editor.

It is not a general-purpose web server: routing is a chain of `if` statements
over `request._path`, and every handler mutates live editor state.

### Module map

| File | Role |
|---|---|
| `index.lua` | Server bootstrap, port, static file serving, method routing |
| `doGet.lua` | GET router |
| `doPost.lua` | POST router |
| `doPut.lua` | PUT router |
| `doDelete.lua` | DELETE router (despite the name, it performs reads) |
| `helper.lua` | `/api/*` handlers, base64/data-URI image decoding, path + file helpers |
| `harness.lua` | Boots a project, holds editor refs (`UI`, tables, selectors), dispatches editor events |
| `controller/toolLayerManager.lua` | Layer/class read (`get`) and write (`put`) |
| `controller/customManager.lua` | Custom component listing (`get`) and scaffold creation (`put`) |
| `pegasus/init.lua` | Socket bind + `enterFrame` accept loop |
| `pegasus/handler.lua` | Per-request: parse, static file, plugin hooks, dispatch to callback |
| `pegasus/request.lua` | Request parsing (first line, querystring, headers, body) |
| `pegasus/response.lua` | Response builder (status, headers, chunked/close, `writeFile`) |
| `pegasus/mimetypes.lua` | `mimetypes.guess(filename)` |
| `pegasus/compress.lua` | Optional gzip plugin (`processBodyData`) |
| `mimetypes.lua` | Second, unused-by-index copy of the same library |
| `yaml.lua` | `yaml.eval(str)`, `yaml.dump(tbl)` |
| `config.lua` | Standalone Solar2D `application` config for the server harness |
| `docs/` | Default document root (a form demo page) |
| `webEditor/` | Built React layout editor (`index.html` + `assets/`) |
| `sampleUI/` | Spare sample images + `sampleUI.lua`, not referenced by any server code |

---

## 2. Bootstrap and lifecycle

```lua
-- index.lua:73
local server = pegasus:new({
  port = '9090',
  location = path,   -- kwikGlobal.PATH.."/server/docs"
})
```

`M.run(params)` (index.lua:248) is the entry point, called from
`kwik/editor/index.lua:284` in `M:runServer(UI)`:

```lua
server.run {
  selectors = selectors,
  UI = UI,
  bookTable = bookTable,
  pageTable = pageTable,
  layerTable = layerTable
}
```

`run` is guarded by `M.isRunning`, initializes the harness, then calls
`server:start(callback)`.

`pegasus:start` (pegasus/init.lua:20):

1. `socket.bind(host, port)` with host default `*`, port default `9090`.
2. `server:settimeout(0)` (non-blocking).
3. Registers `Runtime:addEventListener('enterFrame', self)`.

Each frame, `self:enterFrame()` calls `server:accept()`. On a client it sets a
read timeout (`self.timeout`, default `1`s) and calls
`handler:processRequest(port, client, server)`. So request handling is
synchronous on the render thread, one client at a time, and a slow client
blocks a frame up to the timeout.

Harness init (`harness:init("App", params)`) stores the five references passed
by `runServer`, so `harness.UI`, `harness.bookTable`, `harness.pageTable`,
`harness.layerTable`, `harness.selectors` are available to every handler.

`harness` also provides, for handlers that need to move the editor:
`harness:selectLayer(name)` (harness.lua:62, finds `layerTable.objs[i].text == name`
and fires `entry:touch({phase="ended"})`), `harness:dispatchEevnt(name, args)`
(harness.lua:46, note the typo is the real name), `harness:run(project, src)`
and `harness:gotoScene(project, src)`.

---

## 3. Request pipeline

`pegasus/handler.lua:97` `processRequest(port, client, server)`:

1. Build `Request:new(port, client, server)`. If `request:method()` is nil
   (malformed first line), close the client and return.
2. Build `Response:new(client, self)`; set `response.request = request`.
3. Fire plugin hooks `newRequestResponse`.
4. If `request:path()` is set and `self.location ~= ''`, attempt static file
   serving: `/` or `''` maps to `index.html`, filename is `'.' .. location .. path`,
   status is set to 404 when `lfs.attributes(filename)` fails, then
   `writeFile(file, mimetypes.guess(filename))` or status 404 again.
5. If `self.callback` is set, force `statusCode(200)`, `Content-Type: text/html`,
   then call `self.callback(request, response)`, which is the closure in
   `index.run`.
6. If `response.status == 404`, send the built-in 404 HTML page.

Consequence for extension: step 4 runs before the callback, and step 5 resets
the status to 200. Static content wins for any path that resolves under
`server/docs`. Every API route therefore starts with a non-existent file path,
relying on the 404 path to fall through.

### 3.1 Request object

Fields set in `Request:new`: `client`, `server`, `port`, `ip`,
`querystring` (table), `_firstLine`, `_method`, `_path`, `_params`,
`_headerParsed`, `_headers`, `_contentDone`, `_contentLength`.

Methods:

| Method | Behavior |
|---|---|
| `parseFirstLine()` | Reads one line; `PATTERN_REQUEST` extracts method and path; splits `#`/`?`; `normalizePath` collapses `.`/`..` segments (request.lua:1) |
| `parseUrlEncoded(value)` | `k=v&` pairs into a table |
| `post()` | Nil unless method is POST; parses headers; returns raw body string when `content-type` contains `application`, else a urlencoded table |
| `put()` | Nil unless method is PUT; parses headers; always returns the raw body string |
| `path()` / `method()` | Lazy accessors for `_path` / `_method` |
| `headers()` | Parses header lines into `_headers` (keys lowercased), computes `_contentLength` |
| `receiveBody(size)` | Chunked body read; on timeout returns `partial`; tracks `_contentDone` |

Two details that matter for handlers: `post()` returns a **string** for
`application/*` content types and a **table** for anything else, and
`headers()` must be called before `_contentLength` is valid (both `post()` and
`put()` do it).

### 3.2 Response object

Builder methods, all chainable: `addHeader(k, v)`, `addHeaders(t)`,
`contentType(v)`, `statusCode(code[, text])`, `writeDefaultErrorMessage(code)`,
`sendOnlyHeaders()`, `sendHeaders(stayOpen, body)`, `write(body, stayOpen)`,
`writeFile(file, contentType)`, `close()`.

Semantics worth knowing:

- `statusCode` also builds the status line; unknown codes yield a nil status
  text unless you pass one.
- `write(body)` defaults to `stayOpen = false`, which sends `Content-Length`,
  writes the body, and **closes the client**. This is why every handler can only
  write once.
- `stayOpen = true` switches to `Transfer-Encoding: chunked` and hex-framed
  chunks; `close()` writes the terminating `0\r\n\r\n`.
- `writeFile` reads the whole file and delegates to `write`, so a large asset is
  fully buffered in memory.
- Default `Content-Type` is `text/html` if none is set.

---

## 4. Routing

`index.run`'s callback (index.lua:253) is the whole router:

```lua
if serveWebEditor(request, response) then return end
if serveSavedImage(request, response) then return end

local ret = nil
if request._method == "POST" then
  if request._path == "/hprint" then
    local data = request:post()
    if type(data) == "string" then
      local _type = request._headers["content-type"]:sub(#"application/" + 1)
      ret = parsers[_type](data)
    end
  else
    ret = doPost:process(request, parsers)
  end
elseif request._method == "GET" then
  ret = doGet:process(request)
elseif request._method == "PUT" then
  ret = doPut:process(request, parsers)
elseif request._method == "DELETE" then
  ret = doDelete:process(request)
end

if ret == nil then response:write("null") else response:write(ret) end
```

Points to note when adding a route:

- Unmatched methods return `"null"` with status 200. There is no 405.
- The response body is whatever the handler returns; if it is a table the
  handler must `json.encode` it. `doGet`/`doDelete` do; `doPut`/`doPost` mostly
  return nil (so `"null"`) or a helper's JSON string.
- `/hprint` is handled inline, not in `doPost`.
- `serveWebEditor` and `serveSavedImage` are checked before all of this.

### 4.1 The parsers table

```lua
local parsers = {
  lua  = function(data) ... loadstring(data); pcall(f); json.encode(result) ... end,
  yaml = function(data) return yaml.eval(data) end,
  json = function(data) return json.decode(data) end,
}
```

The key is the content type with the `application/` prefix stripped, so
`Content-Type: application/json` selects `parsers.json`. A `lua` body is
executed with `loadstring` + `pcall`, and the result is JSON-encoded; a failing
chunk returns the error string (traceback trimmed). **This is remote code
execution by design** — see the security section.

### 4.2 Static routes handled before routing

`serveWebEditor` (index.lua:109) maps, for GET only:

| Request path | Served from |
|---|---|
| `/webEditor`, `/webEditor/` | `webEditor/index.html` |
| `/webEditor/<rel>` | `webEditor/<rel>` |
| `/static/<rel>` | `webEditor/<rel>` then `webEditor/react/<rel>` |
| `/app.js`, `/style.css` | `webEditor/<rel>` then `webEditor/react/<rel>` |
| `/assets/<rel>` | `webEditor/assets/<rel>` then `webEditor/react/assets/<rel>` |
| `/favicon.svg`, `/icons.svg` | same two-candidate lookup |

Candidates containing `..` return 400. A miss on a webEditor-shaped path
returns 404 with `text/plain` `Not found`. Requests that do not match any of
these patterns fall through to the API routing.

`serveSavedImage` (index.lua:211) serves GET paths ending in `.png`, `.jpg`,
`.jpeg`, or `.webp` from the fixed save directory. Strips a leading `/saved/`
or `/`, decodes percent escapes, rejects `..`, resolves against
`helper.getFixedSavePaths(harness)`, 404s on miss.

Because this runs for *any* image-suffixed GET path, an image-looking path can
never reach `doGet`. This is why the layout editor's download URL is
`/saved/layout.json` (a `.json`, so it is exempt) while images are
`/saved/<name>.png`.

---

## 5. Endpoints

### 5.1 `GET /health`

`doGet.lua:23`. Returns `{"status":"ok"}`. Handled before the `api` branch.

### 5.2 `GET /api/*`

`doGet.lua:27` delegates to `helper.handleApiGet(request, args, harness)`, where
`args` is `request._path` split on `/` (so `args[1] == "api"`).

| Route | Response |
|---|---|
| `GET /api/health` | `{"status":"ok","api":"layout"}` |
| `GET /api/config` | `{"fixedSavePath":true,"savePath":"App/<book>/assets/images/<page>"}` |
| `GET /api/layout` | A stub: `{"canvas":{"width":1920,"height":1280},"images":[],"groups":[]}` |
| `GET /api/saved` | Array with one `{name="layout",downloadUrl="/saved/layout.json",createdAt=<ms>}` when `layout.json` exists, else `[]` |
| `GET /api/saved/<name>` | Raw text of `layout.json` (both branches read `layoutPath`; `<name>` is ignored), else `{"error":"Not found"}` |

`handleApiGet` returns nil for anything else, so `doGet` falls through to the
project routes.

Verified end to end on the live simulator. `POST /api/layout` round trips, and
the saved-layout reads reflect it:

```
GET  /api/config      -> {"fixedSavePath":true,"savePath":"App/book/assets/images/landscape"}
POST /api/layout      -> {"success":true,"downloadUrl":"/saved/layout.json","layoutName":"layout",
                          "layoutId":1790686304,"savePath":"App/book/assets/images/landscape","warnings":[]}
GET  /api/saved       -> [{"createdAt":1790686304000,"name":"layout","downloadUrl":"/saved/layout.json"}]
GET  /api/saved/layout.json -> {"canvas":{"height":1280,"width":1920},"images":[]}
GET  /health          -> {"status":"ok"}
```

Image variants are written and served correctly. Posting one image with
`imageData1x`/`imageData2x`/`imageData4x` produced `probe.png`, `probe@2x.png`,
and `probe@4x.png` in the save directory, all three retrievable at
`/saved/probe.png` etc. with status 200, and a missing image path correctly
returns 404 `Not found`. Note that writing those files can trip the simulator's
resource watcher; see defect 22.

### 5.3 Project routes (GET)

`doGet:process` (doGet.lua:18) splits `request._path` with `util.split`, which
drops empty segments (`string.gmatch(str, "[^/]+")`, util.lua:222). So the
leading slash of the path contributes no element and `args[1]` is the first
segment: for `/book/page/layer`, `args = {"book","page","layer"}` and `#args == 3`.
A trailing slash is also dropped, so `/book/page/` is treated as `#args == 2`.

| `#args` | Path shape | Action | Response |
|---|---|---|---|
| 1 | `/unittest` | `require("editor.index"):runTest()` | nil → `"null"` |
| 1 | `/app` | `harness:dispatchEevnt("editor.selector.selectApp")`, then read `bookStore` | book list |
| 1 | `/<book>` | If `bookStore` is nil, dispatch `selectApp`; then `harness.bookTable.commandHandler({book=<book>}, nil, true)`; read `pageStore` | page list |
| 2 | `/components/custom` | `customManager.get()` | array of `{name,path}` |
| 2 | `/<book>/<page>` | `harness.pageTable.commandHandler({page=<page>}, nil, true)`, show component selector, `onClick(true, "layerTable")`, read `layerStore` | layer list |
| >=3 | `/<book>/<page>/<layer>[/<class-or-child>]` | `layerManager.get(args)` | `{type, props, class}` |

#### 5.3.1 Verified against a live simulator

Tested on `env.book = "book"`, `env.page = "landscape"` with
`env.props.httpServer = true`, via `Scripts/startSolar2D.command`.

Names are returned, and they do carry the attached classes:

```
GET /book/landscape
{"value":[{"background":[]},{"bg":[]},{"copyright":[]},{"GroupA":[]},
          {"star":{"class":["properties"]}},{"hello":[]}]}
```

The layer-detail response does **not** carry classes as a list in `props`; it
carries them in the sibling `class` field, and `props` is the layer's own
properties table:

```
GET /book/landscape/star/properties     -> works immediately
{"type":"class","class":["properties"],
 "props":{"properties":[{"name":"yScale","value":"NIL"}, ... {"name":"y","value":640.5}]}}

GET /book/landscape/star                -> empty on a cold start
{"type":"layer","class":["properties"],"props":[]}
```

Three verified behaviors matter for any client:

1. **Page init is a precondition for the layer routes.** `layerManager.get`
   iterates `layerTable.objs`, which the page store listener populates.
   On a cold simulator `GET /book/landscape/star` returns the literal body
   `null` (no row matched, `ret` stays nil). Calling `GET /book/landscape`
   first renders the layer table and the subsequent layer call returns the
   object with `class: ["properties"]`. So a client must request the layer list
   before any layer detail; the class endpoint is not affected and works on a
   cold start.
2. **`{type="layer", props=[]}` is a bug, not an empty layer.** The rows are
   found correctly but the props table never fills. Root cause:
   `layerTableCommands.commandHandler` dispatches via `UI:dispatchEvent`
   (layerTableCommands.lua:238), and `UI:dispatchEvent` prepends the page name
   to the event (controller/ApplicationUI.lua:54):
   `params.name = self.page .. "." .. params.name`, so the event actually
   dispatched is `landscape.editor.selector.selectLayer`. The robotlegs command
   is mapped to the unprefixed name `editor.selector.selectLayer`
   (editor/index.lua:164-167), so nothing handles it and `propsTable` stays
   empty. The same file calls `UI.scene.app:dispatchEvent` directly at
   layerTableCommands.lua:335 and :369, which is correct. `doDelete` shares the
   bug; `/book/landscape/star` is affected on both GET and DELETE.
3. **The class list in `class` is reliable while `props` is not**, which is a
   useful split if you need to ship a client before fixing the server.

Confirmed fix (runtime patch, no file change): redefine `UI.dispatchEvent` to
stop prefixing, after which every layer route returns its own distinct props.

```lua
local UI  = require(kwikGlobal.ROOT.."editor.parts.layerTable").UI
local app = UI.scene.app
UI.dispatchEvent = function(self, params) return app:dispatchEvent(params) end
```

After that patch the same queries return real per-layer data:

```
star       class=[properties] name=star      width=184  x=960  type=png  21 props
hello      class=[]           name=hello     width=922  x=985  type=png  20 props
bg         class=[]           name=bg        width=1920 x=960  type=png  20 props
copyright  class=[]           name=copyright width=134  x=67   type=png  20 props
```

`doDelete:process` duplicates the project routes but reads with
`harness:selectLayer` and `propsTable:getValue()` directly, and returns
`{type="layer"|"class", props=..., class={...}}`. It has the same `#args`
shape, so `DELETE /book/page/layer` resolves the same target as the GET. It
does **not** implement `createBook`/`createPage`; despite the name there is no
delete logic. Its `#args >= 4` class branch is broken (see section 5.3 note and
defect 8).

`layerManager.get` (toolLayerManager.lua:10) is the canonical
implementation: it sets `layerTable.altDown = true`, walks `layerTable.objs`
for a row whose `layer == args[3]` and `class == ""`, calls
`harness:selectLayer(args[3])`, collects `ret.props` from
`propsTable:getValue()` and `ret.class` from `obj.classEntries`. With
`args[4]` it looks for a matching class entry, fires
`classObj:touch({phase="ended"})`, then reads
`harness.UI.editor:getClassModule(args[4]).controller:useClassEditorProps(harness.UI)`
and sets `ret.type = "class"`. If no class matches it looks in
`obj.childEntries` and returns the child's props and classes. It resets
`layerTable.altDown = false` afterwards.

Treat `layerManager.get` as the reference implementation. `doGet` delegates to
it, so GET is the healthy path. `doDelete` is a stale inlined copy with two
divergences: it calls `harness.UI.editor:getTool(...)` (which does not exist on
the editor; the real accessor is `getClassModule`, editor/index.lua:86) at
doDelete.lua:86, and it calls `useClassEditorProps()` with no argument at
doDelete.lua:87. `doPost` has the same `getTool` + no-argument pair at
doPost.lua:98-99. Since `getTool` is nil, the `#args >= 4` class-edit path in
`doDelete` and `doPost` errors out before reaching `useClassEditorProps`.

### 5.4 `POST /hprint`

Handled inline in `index.lua` (see the routing section). Body must be a string;
content type `application/lua` selects the `lua` parser, which evaluates the
body and JSON-encodes the result. The intended client is
`xeus/hprint_ini.lua`, which posts code from an Ilua/Jupyter kernel to
`http://localhost:9090/hprint` and prints the response. Note that several
checkouts have the path as `/n` instead of `/hprint`, so confirm which one your
tree uses before wiring a client.

Verified: this is the fastest way to introspect live editor state, and it is
what proved defects 20 and 21. The body must be a chunk that `return`s a value
(`loadstring` is called without a `return` prefix), and globals such as `json`
are not visible, so require them explicitly. `kwikGlobal.ROOT` is available.

```python
import urllib.request
def hprint(code):
    req = urllib.request.Request("http://localhost:9090/hprint",
        data=code.encode(), headers={"Content-Type": "application/lua"})
    return urllib.request.urlopen(req, timeout=25).read().decode()

print(hprint('''
local json = require("json")
local lt = require(kwikGlobal.ROOT.."editor.parts.layerTable")
local app = lt.UI.scene.app
local seen = {}
local orig = app.dispatchEvent
app.dispatchEvent = function(self, p) table.insert(seen, tostring(p.name)); return orig(self, p) end
lt.altDown = true
for i = 1, #lt.objs do
  local o = lt.objs[i]
  if o.layer == "star" and o.class == "" then o:touch({phase="ended"}) end
end
lt.altDown = false
app.dispatchEvent = orig
return json.encode({page = lt.UI.page, captured = seen})
'''))
```

A `loadstring` failure returns the error text rather than JSON, which makes
syntax mistakes easy to spot.

### 5.5 `POST` project routes

`doPost:process(request, parsers)` (doPost.lua:14):

1. `GET`-style guard: if `args[1] == "api" and args[2] == "layout"`, delegate to
   `helper.handleApiLayoutPost`. This is the layout editor's save endpoint.
2. Otherwise read `request:post()`. Only a **string** body is processed; a table
   body is merely printed.
3. `_type` = content type after `application/`, `parsers[_type](data)`.
4. Branch on `#args`: 1 → app or book props (both stubs), 2 → page props
   (stub) or `components/custom`, >=3 → layer/class props.

The >=3 branch walks `layerTable.objs` for `obj.layer == args[3] and obj.class == ""`.
With `#args == 4` it finds the class entry via a local `findFrom`, fires
`classObj:touch({phase="ended"})`, reads
`harness.UI.editor:getTool(args[4]).controller:useClassEditorProps()`, merges
the posted keys into that props table, and calls
`tool.controller:setValue(props, classObj.index)`. When no class entry exists it
dispatches `editor.selector.selectTool` with `class = args[4], isNew = true`,
which is the "create a class" path used by custom classes such as transition2.

As with `doGet`, `args[1] == "components" and args[2] == "custom"` is
unreachable: the `#args == 2` branch matches first.

### 5.6 `POST /api/layout` (layout save)

`helper.handleApiLayoutPost` (helper.lua:261). This is the only endpoint with
real persistence logic, and the best template for new write endpoints.

Input: `body.layout` or the body itself. Required: `layout.canvas` (table) and
`layout.images` (array). Failure returns `{success=false, error=...}` — but note
these are still HTTP 200 responses.

Flow:

1. `helper.getFixedSavePaths(harness)` → `saveRel = "App/<book>/assets/images/<page>"`,
   `saveAbs` (absolute), `layoutPath = saveAbs .. "/layout.json"`. Book and page
   come from `UI.editor.currentBook` / `UI.editor.currentPage`, falling back to
   `UI.book` / `UI.page`. `currentPage` is never assigned by the editor
   (editor/index.lua assigns only `currentBook` at :441, and the
   `currentPage` line is commented out), so the page segment always comes from
   `UI.page`.
2. `helper.ensureDirRecursive(saveAbs)` via `lfs.mkdir`.
3. Pre-pass: every image **without** incoming data registers its base name in
   `occupiedBaseNames`, so incoming images cannot collide with existing files.
4. Main pass per image: `img.path`/`img.originalPath` are set to the base name;
   for images with incoming data a colliding base is renamed via
   `makeUniqueBaseName` (`foo.png` → `foo_2.png`). Missing variants among
   `imageData4x`/`imageData2x`/`imageData1x` (and legacy `imageData`) are
   collected into `warnings`, logged, and returned.
5. Variant data URIs are decoded with `helper.writeDataUri` and written as
   `<base>@4x.png`, `<base>@2x.png`, and `<base>` respectively; then the
   `imageData*` keys are stripped from the payload so `layout.json` stays small.
6. `layout.json` is written by `json.encode`.
7. Response: `{success=true, layoutId=os.time(), layoutName="layout",
   downloadUrl="/saved/layout.json", warnings=[], savePath=saveRel}`.

Data-URI handling details: `hasIncomingImageData` requires a string starting
with `data:` on `imageData`, `imageData4x`, `imageData2x`, or `imageData1x`.
`extractBase64` accepts a `data:image/...;base64,` prefix or falls back to
everything after the first comma. `decodeBase64` is a hand-rolled pure-Lua
decoder; it strips non-base64 characters, so a malformed payload decodes to
garbage rather than erroring.

### 5.7 `PUT` routes

`doPut:process(request, parsers)` (doPut.lua:18):

| `#args` | Path | Action |
|---|---|---|
| 1 | `/app` | Stub ("create app settings") |
| 1 | `/<book>` | `scripts.createBook(book)` |
| 2 | `/<book>/<page>` | `scripts.createPage(args[1], args[2])` |
| 2 | `/components/custom` | `customManager.put(args[3])` (unreachable; see note) |
| >=3 | `/<book>/<page>/...` | `layerManager.put(args, queries)` |

`queries` is a copy of `request.querystring`. The body is parsed and printed but
never used for the create paths.

`layerManager.put` (toolLayerManager.lua:122):

- Reads `book = args[1]`, `page = args[2]`, `class = queries["class"]`, and
  resolves the target with `layerTable.findObj(layerTable.objs, args, 3)`
  (layerTable.lua:549), which descends `childEntries` for nested layer paths
  (`args = {"book","page","groupOne","groupTwo","childLayer"}`).
- **`class == nil` (create a layer):** when the object does not already exist it
  builds a default props table (`x`/`y` at content center, white fill, `text` =
  layer path, width 128, `systemFont`, size 18, centered), builds the layer
  path from `args[3..]`, loads `App.<book>.components.<page>.index`, calls
  `editorUtil.createIndexModel(scene.model, layer)` and appends
  `{name = layer}` to `components.layers`, then renders and saves four files:
  `editorUtil.renderIndex`, `editorUtil.saveIndex`, and
  `controller:render` / `controller:save` for the layer. Returns
  `scripts.copyFiles(files)`. Returns nil when the layer already exists.
- **`class ~= nil` (attach or edit a class):** requires the object to exist,
  then `save(book, page, obj.layer, class, data, index, isNew)`.

`save` (toolLayerManager.lua:97) reads the decoded class model via
`harness.UI.editor:getClassModule(class).controller:read(book, page, layer, class, isNew)`,
takes `decoded[index]`, merges the posted data over it, and dispatches
`editor.classEditor.save` with `decoded` and `props`. It references a global
`UI` at toolLayerManager.lua:114 where `harness.UI` is meant.

### 5.8 `customManager` (custom components)

- `get()` lists files under `components/custom` in the resource directory,
  returning `{name=file, path=util.PATH(dir.."/"..file)}`. It relies on
  `lfs.chdir` succeeding and on `util.isFile`. `doGet` guards the `#args == 2`
  branch with an inner `if` (doGet.lua:65), so `GET /components/custom` really
  does reach it; it is the correct pattern to copy for a new `#args == 2`
  resource, unlike the `elseif` version in `doPost`/`doPut`.
- `put(className)` writes a skeleton component to
  `components/custom/<className>.lua` in the **temporary** directory, then
  calls `scripts.publish({dst})` to move it into the project. `doPut`'s
  `#args == 2` branch matches before its `components/custom` branch
  (doPut.lua:59 vs :63), so `PUT /components/custom/<class>` runs
  `scripts.createPage("components", "custom")` instead and `put` is
  unreachable; `customManager.put(args[3])` would also receive nil there.

---

## 6. Layout editor front end

`webEditor/index.html` mounts `/assets/index-BFrp9FXN.js` and calls it
"Image Layout Editor". The bundle's only server calls, extracted from the
minified source, are `/api/config`, `/api/layout`, and `/api/saved` (GET) plus
the same paths for POST/PUT/DELETE. So the supported surface for the front end
is deliberately narrow: fetch config (save path), fetch a stub layout, list and
fetch saved layouts, and save a layout.

---

## 7. Extending

### 7.1 Add an API endpoint

Add a branch to `helper.handleApiGet` (reads) or `handleApiLayoutPost`-style
handler (writes), keyed on `args[2]` / `request._path`, and return a JSON
string. If you add a new path family, wire it from `doGet`/`doPost` the same way
`api` is wired (`doGet.lua:27`, `doPost.lua:18`) and always return
`json.encode(...)` explicitly, since the router writes raw return values.

Do not rely on returning a table: only `doGet` and `doDelete` JSON-encode their
return, and only at the very end of `process`.

### 7.2 Add a project route

The path grammar is fixed by `#args` branching, so a new resource under a book
needs its own branch placed **before** the generic `#args >= 3` case, and it
must not be image-suffixed (see `serveSavedImage`). The `components/custom`
cases are the cautionary example of a branch that can never fire.

### 7.3 Add a method

`index.run` handles POST/GET/PUT/DELETE. A new verb needs a new `elseif` and a
new `do<Verb>.lua` following the existing shape: `newModule(name)`,
`M:process(request, parsers)`, return a string or nil.

### 7.4 Serve new static content

Add candidates to `serveWebEditor`, keeping the `..` rejection. Anything you
place under `server/docs` is served by the pegasus handler's own file logic
before the callback, with no path check beyond `normalizePath`; prefer the
explicit candidate lists.

### 7.5 Use the plugin hooks

`pegasus/handler.lua` calls `alterRequestResponseMetaTable`,
`newRequestResponse`, `beforeProcess`, `afterProcess`, `processFile`, and
`processBodyData` on each entry of `handler.plugins`. Any of these returning a
truthy value stops the chain. `pegasus/compress.lua` implements
`processBodyData` as a gzip example. However, `index.run` constructs pegasus
with `{port, location}` only — `server.plugins` defaults to `{}` — so no plugin
is active today. Enabling one means passing `plugins = { Compress:new{...} }`
at index.lua:73.

### 7.6 Change the port or document root

Both are literals in the pegasus constructor at index.lua:73-76. `config.lua`
is unrelated: it is a standalone `application` table for running the server
harness as its own Solar2D project (320x480 letterbox, `@2x`/`@4x` suffixes).

---

## 8. Constraints and known defects

Read these before extending; several will bite a new endpoint.

1. **`ResouceDirectory` typo.** index.lua:71 (`path` for `server/docs`) and
   harness.lua:4 both use `system.ResouceDirectory`, which does not exist. So
   `path` is nil, `location` is nil, and `Pegasus:new` falls back to `''`.
   With `location == ''`, `handler:processRequest` skips the entire static file
   branch (`handler.lua:113` requires `self.location ~= ''`), so `server/docs`
   is never served and every request reaches the callback. Before you "fix" it,
   note that enabling `location` breaks the API: for any path that *does*
   resolve under `docs/`, `handler.lua:130` calls `writeFile`, which calls
   `write` and closes the client, and then `handler.lua:141` still invokes the
   callback, which writes a second time into the closed socket. The 404 page at
   `handler.lua:144` is unreachable while a callback exists, because the
   callback sets the status back to 200 at `handler.lua:137`. `webEditorPath` on
   index.lua:72 uses the correct `ResourceDirectory`, which is why
   `/webEditor/*` works regardless. Also `harness.root` (harness.lua:4) is
   unused: `M.run`/`M:gotoScene` use the string `"App"` via `projRoot`, not the
   resource directory.
2. **RCE by design.** `POST /hprint` executes any Lua sent to it via
   `loadstring` + `pcall`. It is unauthenticated and `Pegasus:new` defaults
   `host` to `*`, so the socket is not bound to loopback. Treat it as a
   local-only debug channel; bind explicitly and add a guard before exposing
   it, and note that several checkouts expose the same handler at `/n`.
3. **No auth, no CORS, no CSRF token.** Any local process can drive the editor.
4. **One request at a time, on the render thread.** Handlers mutate live editor
   state synchronously inside `enterFrame`; heavy work stalls the simulator.
5. **Status codes are nearly always 200.** Errors are returned as
   `{success=false, error=...}` or `{"error":"Not found"}` bodies. Only the
   static paths emit real 400/404 statuses.
6. **`doPost` ignores non-string bodies** and silently prints tables, so
   urlencoded posts to project routes do nothing.
7. **Branch ordering kills `components/custom` in POST and PUT.** `doPost.lua:52`
   and `doPut.lua:59` both match `#args == 2` before their
   `args[1] == "components" and args[2] == "custom"` branch
   (doPost.lua:55, doPut.lua:63), so those branches are dead and
   `customManager.put` is unreachable. `doGet` gets it right by nesting an
   inner `if` inside the `#args == 2` branch (doGet.lua:65) — copy that shape.
   Note the `#args >= 3` case is an `else`, so a `components/custom/<name>`
   path cannot be distinguished from a layer path either.
8. **`editor:getTool` does not exist.** `doPost.lua:98` and `doDelete.lua:86`
   call it; the editor exposes `getClassModule` (editor/index.lua:86). Only
   `layerManager` uses the correct accessor.
9. **`doDelete` is a stale inlined copy of `doGet`'s project routes**, not a
   delete implementation: it reads the same shapes and shares the
   `getTool`/`useClassEditorProps` defects listed above. `GET` itself is fine
   because `doGet` delegates to `layerManager.get`.
10. **`doPut`'s `save` dispatches with a global `UI`**
    (toolLayerManager.lua:114) instead of `harness.UI`.
11. **`GET /api/saved/<name>` ignores `<name>`** and always returns
    `layout.json`; there is exactly one saved layout.
12. **Duplicate libraries.** `server/mimetypes.lua` and
    `server/pegasus/mimetypes.lua` are two copies of the same module; `index.lua`
    uses the top-level one and `handler.lua` uses the pegasus one.
    `server/yaml.lua` is required by every `do*.lua` but only `index.lua`'s
    `parsers.yaml` actually calls it.
13. **Large uploads are buffered whole.** `writeFile` and `receiveBody` read
    entire payloads into memory; base64 images arrive as one string.
14. **`harness:init` overwrites `projRoot` with its argument**, so the call from
    `index.run` (`harness:init("App", params)`) is what makes `harness:run`
    resolve project modules under `App/`.
15. **`harness.lua` has a commented block of monkey-patches** for
    `display.newImage`, `system.pathForFile`, `audio.loadSound`, etc.
    (harness.lua:81-208). They are inert; uncommenting changes global behavior
    for the whole editor.
16. **`harness:selectLayer` matches on `entry.text`,** not `entry.layer`, while
    every other lookup in the server matches `obj.layer`. Top-level rows and
    parent rows have a clean `text` (layerTable.lua:320 overwrites it with
    `obj.layer`), but a nested **leaf** row keeps the `"├ "` / `"└ "` prefix set
    at layerTable.lua:224, so it cannot be selected through this helper.
17. **`doPut` parses the body and then drops it.** The body is decoded and
    printed in doPut.lua:29-43, but the only consumer receives
    `layerManager.put(args, queries)` (doPut.lua:66). Inside `put`, the class
    save path calls `save(book, page, obj.layer, class, data, index, isNew)`
    where neither `data` nor `isNew` is a parameter or local, so both resolve to
    globals and are nil (toolLayerManager.lua:173). The `class == nil` create
    path builds its own default props and ignores the body entirely, so a PUT
    cannot set a new layer's initial props.
18. **`response:write` closes the client on the first call.** With
    `stayOpen = false` (the default) the response is finished after one write.
    That is why handlers must return a value rather than write themselves: the
    router writes once (index.lua:285-290). The failure case to watch is
    `handler.lua:144`, which writes the 404 page *after* the callback has
    already written, which would send into a closed socket. It is dead code
    today only because the document root is nil (defect 1).
19. **`M.run` has no way to stop.** There is no `server:stop`, no removal of the
    `enterFrame` listener, and `M.isRunning` is only ever set to true
    (index.lua:293), so a second `run` is a no-op and the port stays bound for
    the process lifetime.
20. **`GET|DELETE /book/page/layer` returns `props: []` because of an event-name
    mismatch.** `layerTableCommands.commandHandler` dispatches through
    `UI:dispatchEvent` (layerTableCommands.lua:238), which prepends the page
    name (controller/ApplicationUI.lua:54-56), producing
    `landscape.editor.selector.selectLayer` while the command is mapped to the
    unprefixed `editor.selector.selectLayer` (editor/index.lua:164-167). The
    `class` list in the response is still correct, and the class endpoint works,
    so the failure is easy to miss. Verified and confirmed fix in section 5.3.1.
    Watch for this pattern anywhere else that calls `UI:dispatchEvent` for an
    `editor.selector.*` event.
21. **Layer routes silently return `null` until the page has been initialized.**
    `layerManager.get` needs `layerTable.objs`, which only the page store
    listener populates, so a cold client must call `/<book>/<page>` first.
    Returning `"null"` with status 200 rather than an error makes this a
    confusing first-run failure. Verified in section 5.3.1.
22. **The resource-change watcher can reset the server mid-request.**
    `Scripts/startSolar2D.command` sets
    `relaunchSimulatorOptionForResourceChangeNotification` to 1 by default.
    `POST /api/layout` writes into `App/<book>/assets/images/<page>/`, which the
    simulator watches; writing image files can trigger a relaunch while your
    request is still in flight, producing a connection reset. Observed exactly
    this. Use `Scripts/startSolar2D.command --refresh-off` (sets the flag to 2)
    when driving the save endpoint from a script.
23. **`loadPage` crashed when a book has no `models` folder (fixed).** Selecting
    such a book raised
    `Application.lua:288: bad argument #1 to 'chdir' (string expected, got nil)`
    in `lfs.chdir(path)`. The auto-create branch above it called
    `lfs.mkdir(full)` but never re-resolved `path`, which was already `nil`,
    and the code then chdir'd into it. Because `path` is `nil`,
    `system.pathForFile` had always returned `nil` for these books, so
    auto-creation could never take effect either. The page list now comes from
    the book's `index.lua` (it always did) and the `chdir` is gone; `path` is
    re-resolved after `mkdir` so a created folder is used on the next load.
    Verified on the `asset` book, whose empty `models/` folder was created by
    this path.

---

## 9. Adding an endpoint: worked shape

Reads: extend `helper.handleApiGet` and return a JSON string.

```lua
function M.handleApiGet(request, args, harness)
  if args[2] == "myroute" then
    local book, page = M.getCurrentBookAndPage(harness)
    return json.encode({ book = book, page = page })
  end
  -- existing branches ...
  return nil
end
```

Writes: follow `handleApiLayoutPost` — validate the body, return
`json.encode({ success = false, error = "..." })` on bad input, do the file
work with `M.ensureDirRecursive` + `M.writeBinaryFile`, and return
`json.encode({ success = true, ... })`. Register the route in `doPost` next to
the existing `api/layout` check:

```lua
if args[1] == "api" and args[2] == "myroute" then
  return helper.handleApiMyRoute(data, request, parsers, harness)
end
```

Then verify by hand, since there is no test suite for the server. Start the
simulator with `Scripts/startSolar2D.command --refresh-off` (the resource
watcher will otherwise relaunch the app when you save files), and remember the
ordering rule from section 5.3.1: call the layer list before a layer detail.

```bash
# health / config
curl http://localhost:9090/health
curl http://localhost:9090/api/config

# project tree (page init must come before any layer detail)
curl http://localhost:9090/bookFree
curl http://localhost:9090/bookFree/page1
curl http://localhost:9090/bookFree/page1/title

# layout save (JSON)
curl -X POST http://localhost:9090/api/layout \
  -H 'Content-Type: application/json' \
  -d '{"layout":{"canvas":{"width":1920,"height":1280},"images":[]}}'
```

Requires the simulator running with `env.props.httpServer = true`; the startup
log must show `Pegasus is up on 0.0.0.0:9090`. Note the server binds to all
interfaces, and `POST /hprint` executes arbitrary Lua, so treat this as a
localhost-only channel.

The `layer` detail route currently returns empty `props`; confirm against
section 5.3.1 before trusting it, or patch `UI.dispatchEvent` as shown there.
