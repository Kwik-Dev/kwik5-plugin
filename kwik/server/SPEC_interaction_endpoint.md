# Interaction Dispatch Endpoint Spec

Design for an endpoint that receives a request and synthesizes a pointer event
onto a Kwik layer object, so the resulting interaction (button, drag, canvas,
swipe, ...) fires exactly as it would from real input.

Companion to `SPEC_interaction_test.md` in
`Solar2D/Test/SPEC_interaction_test.md` (this repo is reached from the
sample-books repo through the `Solar2D/lua_modules/kwiksher` symlink). That
document specifies how a **unit test** drives an interaction from inside the
simulator. This one specifies how the **server** does the same thing from an
HTTP request.

**Design decision: no `universe` field.** The original draft made the caller
declare whether the target was an editor row or a scene object, and derived the
dispatch call from that. That was wrong. The object type is an implementation
detail, and it is not what the caller knows or cares about — the caller knows
the layer name and which stimulus to apply. So the request names a **channel**
(`tap`, `touch`, `swipe`, `accelerometer`, `release`, `select`, `alt`,
`control`, `rightClick`), and the handler maps channel to the right call. See
section 3 for the mapping and section 1.1 for why the mapping is unambiguous.

Every behavior below was checked on a live simulator
(`env.book = "book"`, `env.page = "landscape"`, then `interaction/button`,
`interaction/drag`, `interaction/canvas`) with `env.props.httpServer = true`,
using `POST /hprint` for introspection.

### Implementation status

Implemented in `kwik/server/controller/interactionManager.lua`, wired from
`doPost.lua` and routed by `index.lua`. The acceptance checklist in section 7
runs from `Solar2D/Test/verify_interaction_endpoint.py` in the sample-books repo:

```
Scripts/startSolar2D.command --singleton --refresh-off
python3 Solar2D/Test/verify_interaction_endpoint.py
```

Two corrections to the design below, both found while implementing:

1. **`swipe` must dispatch under the dmc gesture event name.** `layer_swipe`
   registers with `Gesture.SWIPE_EVENT`, which `dmc_gesture.lua:48` defines as
   the string `"swipe_event"`, not `"swipe"`. Dispatching `name="swipe"`
   reaches nothing. The handler reads the real constant at runtime
   (`swipeEventName()`), falling back to `"swipe"` if `dmc_gesture` is absent.
2. **`properties.btaps` is on the layer module, not the display object.**
   `obj.properties` is never assigned in the plugin, so the `numTaps` default
   has to be read back from `package.loaded` by matching
   `properties.target == layer` (section 2.1). `obj.btaps` is still checked
   first in case a layer class does attach it.

Also decided while implementing: the endpoint answers from a timer when a
request needs `settleMs`, `book`/`page` selection, or a non-zero `stepMs`, which
means the response is written after the request callback returns. `index.lua`
therefore skips its `"null"` write when `response._deferred` is set, and
`doPost:process` forwards the response object. Without that, the deferred write
would target an already-closed socket.

---

## 1. The two object types, and why the caller should not name them

Both are reached by a layer name, and they do **not** share a pointer-event API.

| | Editor row | Scene object |
|---|---|---|
| Reached by | `layerTable.objs[i]` | `UI.sceneGroup[name]` |
| Identity | plain Lua table | Solar2D display object |
| Fields | `layer`, `class`, `text`, `rect`, `parentObj`, `classEntries` | `x`, `y`, `alpha`, plus whatever the layer class attached |
| `obj.touch` | a **function**, so `obj:touch{...}` works and selects the row | absent unless the layer class defines one |
| `dispatchEvent` | present **via metatable `__index`**, not as a raw field | present, dispatches to registered listeners |
| Listener registry | none | `addEventListener("tap"/"touch"/"accelerometer", ...)` |
| `altDown` / `controlDown` | on the table; read at dispatch time | not applicable |

Two findings that decide the design:

1. **`obj:touch{...}` is a method call, not an event.** It works only where a
   field named `touch` exists. Editor rows have one; scene objects do not, and
   calling it there raises `attempt to call method 'touch' (a nil value)`.
   Verified on `interaction/drag` (`rect_0`, `ellipse_0`) and
   `interaction/canvas` (all 13 layers).
2. **`dispatchEvent` exists on both**, but on editor rows it is inherited rather
   than owned. Verified: `rawget(row,"dispatchEvent") == nil` while
   `row.dispatchEvent` is a function, and the row's metatable has an `__index`
   function. `helper.selectLayer` relies on exactly this for the context menu
   (`helper.lua:195`). **This corrects an earlier claim in this document that
   `dispatchEvent` was absent from editor rows** — a `rawget` probe gave the
   wrong answer.

### 1.1 Channels are unambiguous

Each channel has exactly one correct call. Note that an editor row responds to
*both* `touch` and `dispatchEvent`, so a channel naming a stimulus (`select`,
`alt`) must resolve to the row, while a channel naming an interaction (`swipe`)
must resolve to the scene object. That is a property of the channel, not
something the caller should have to state.

| Channel | Target | Precondition | Call |
|---|---|---|---|
| `select` | editor row | none | `row:touch{phase="ended"}` |
| `tap` | editor row | none | `row:tap{target=row}` — for tables whose rows define `tap` instead of `touch` |
| `alt` | editor row | none | `rowTable.altDown = true`; then as `select`; reset |
| `control` | editor row | none | `rowTable.controlDown = true`; then as `select`; reset |
| `rightClick` | editor row | row selected | `row:dispatchEvent{name="mouse", target=row, isSecondaryButtonDown=true, x=, y=}` |
| `tap` | scene object | none | `obj:dispatchEvent{name="tap", target=obj, numTaps=N}` |
| `touch` | scene object | none | `obj:dispatchEvent{name="touch", phase=, id=, target=obj, x=, y=}` |
| `swipe` | scene object | none | `obj:dispatchEvent{name="swipe", phase="ended", direction=, target=obj}` |
| `accelerometer` | scene object | none | `obj:dispatchEvent{name="accelerometer", target=obj, ...}` |
| `release` | scene object | `obj.on` exists | `obj.on({target=obj})` |

`select`, `alt`, and `control` are one stimulus at three modifier settings: they
share a single table of rows, so they resolve to the same module (`layerTable`)
and differ only in the modifier. `alt` and `control` are `select` plus a flag,
not separate calls.

**`tap` is overloaded by design, and it is the one channel that must pick a call
at runtime.** It means "the row's own tap" in both worlds, and the editor tables
do not agree on which method their rows carry:

| Table | row method to call | verified |
|---|---|---|
| `layerTable` | `touch` | yes |
| `bookTable` | `touch` | yes |
| `pageTable` | `tap` | yes |
| `assetTable`, `variableTable`, `timerTable`, `groupTable` | not yet inspected | no |

Both methods are dispatchable on the same row, so `tap` can resolve as: use
`row.touch` if present, else `row.tap`, else fail. That is the single place a
capability check is legitimate, because the row method varies per table rather
than per caller. Every other channel is a fixed call.

---

## 2. Verified event channels per interaction

This is the authoritative table. "Correct dispatch" is the call that actually
fired the interaction; "silent" means the call was accepted but nothing
happened, which is the failure mode to guard against.

| Interaction | Registration in the layer class | Correct synthetic dispatch | Live result |
|---|---|---|---|
| Button, `eventType="tap"` | `obj.tap = function`; `obj:addEventListener("tap", obj)` (`layer_button.lua:136-148`) | `obj:dispatchEvent{name="tap", numTaps=N, target=obj}` | **verified**: `actWitch` fired and the action command ran (`native.showAlert("action","witch")`) |
| Button, `eventType="touch"` | `widget.newButton{onRelease=...}`; `obj.on = onReleaseHandler` (`layer_button.lua:15-66`) | `obj.on({target=obj})` | **direct**: `obj.on({target=obj})` fired the action (`hello|English`). **`dispatchEvent{name="touch"}` is silent** |
| Canvas / freehand draw | `addEventListener("touch", fn)` (`layer_canvas.lua:130`) | `obj:dispatchEvent{name="touch", phase="began"/"moved"/"ended", target=obj, x=, y=}` | **verified** dispatch accepted, no error |
| Drag / Pinch / Spin | `dmc_multitouch` `TouchMgr:register` -> `addEventListener("touch", callback)` (`dmc_touchmanager.lua:202-213`) | `obj:dispatchEvent{name="touch", phase=..., id=..., target=obj, x=, y=}` | **verified** the dmc callback received the event (object moved, dispatched scene events) |
| Swipe | `addEventListener(Gesture.SWIPE_EVENT, handler)` (`layer_swipe.lua:53`) | `obj:dispatchEvent{name="swipe", phase="ended", direction="left", target=obj}` | not driven live; handler reads `event.phase` and `event.direction` |
| Shake | `self.obj:addEventListener("accelerometer", ...)` (`layer_shake.lua:25`) | `obj:dispatchEvent{name="accelerometer", ...}` | not driven live; has `createShakeEmulator` instead |
| Editor select | `layerTable.lua:243-247` (`obj.touch`) | `row:touch{phase="ended"}` | **verified**: sets `UI.editor.currentLayer` to the row's layer |
| Editor alt | `layerTable:isAltDown()` -> `showLayerProps`/`showClassProps` | set `altDown`, then `row:touch{phase="ended"}` | **verified**: sets `currentLayer` and opens the props path |
| Editor control | `layerTable:isControlDown()` -> `multiSelections` | set `controlDown`, then `row:touch{phase="ended"}` | **verified**: accepted, no error |
| Editor right click | `mouseHandler` -> `buttons:showContextMenu` | `row:dispatchEvent{name="mouse", isSecondaryButtonDown=true, ...}` | **verified**: populates `buttons.contextMenuOptions` with the layer, when the row is already selected |
| Scene right click | none | nothing to dispatch | **verified**: `dispatchEvent{name="mouse", isSecondaryButtonDown=true}` produces no effect |

Note the button row: the draft previously listed `obj:tap{...}` (direct method
call) as an alternative. Both work, but `dispatchEvent` is the canonical form
because it is the same call the real event path uses, and it is the only form
that works for the other channels. Prefer it everywhere.

### 2.0 Editor channels have their own preconditions

Verified for `rightClick`: `layerTableCommands.mouseHandler` only opens the menu
when `event.isSecondaryButtonDown and event.target.isSelected`. Forcing
`row.isSelected = true` produced
`contextMenuOptions = {layer="kwkwitch", class=""}`; without it, nothing. So
`rightClick` implies a preceding `select`.

`select` itself toggles: `singleSelection` clears the row if it is the current
selection and already selected. Verified — after selecting `kwkwitch`,
`row.isSelected` was `false` because the preceding test had left it selected. A
dispatch endpoint should therefore record `isSelected` before and after rather
than assuming its dispatch selected the row.


### 2.1 `numTaps` is load-bearing

`layer_button.lua:136-148` filters on tap count when `properties.btaps` is set:

```lua
if props.btaps and event.numTaps then
  if event.numTaps == props.btaps then
    UI.scene:dispatchEvent({name=eventName, event=event})
  end
else
  UI.scene:dispatchEvent({name=eventName, event=event})
end
```

Verified on `interaction/button`: `obj:tap{numTaps=1}` fired `actWitch`,
`obj:tap{numTaps=2}` produced an empty dispatch list. A dispatch helper that
omits `numTaps` still works (the `else` branch), but it cannot exercise
double-tap interactions, so `numTaps` must be a request field.

### 2.2 `event.target` is the display object, and it is not supplied for you

`dispatchEvent` does **not** fill in `target`. Verified with a method-style
listener (`obj:addEventListener("tap", obj)`, the shape `layer_button.lua` uses):
the listener receives the payload table as-is, so `event.target` is `nil` unless
you passed it.

```lua
o:dispatchEvent{name="tap", numTaps=1}          -- event.target == nil
o:dispatchEvent{name="tap", numTaps=1, target=o} -- event.target == o
```

Real events from Solar2D carry `target` automatically; a synthesized event does
not. That is the whole reason a dispatch helper must inject it, and why the
endpoint request needs a `target` field to opt back out.

Who actually reads `event.target`:

**Interaction layer classes (7).** These use it as their entry point to find
their own configuration, so omitting it raises a Lua error rather than silently
doing nothing. All verified by calling the handler with and without `target`:

| Class | Line | Code | Without target |
|---|---|---|---|
| `layer_swipe.lua` | 6-8 | `local target = event.target or {}; local props = target.swipe; local UI = props.UI` | errors: `attempt to index local 'props' (a nil value)` |
| `layer_spin.lua` | 8-10 | `local target = event.target; local props = target.spin` | errors: `attempt to index local 'target' (a nil value)` |
| `layer_pinch.lua` | 8-10 | `local obj = event.target; local props = obj.pinch` | same pattern |
| `layer_shake.lua` | 4-5 | `local target = event.target; local props = event.target.shake` | same pattern |
| `layer_parallax.lua` | 5-7 | `local obj = event.target; local props = obj.parallax` | same pattern |
| `layer_drag.lua` | 48 | `local target = event.target`, then `target.isFocus`, `target.parent`, `target.bodyType` | errors |
| `layer_button.lua` | 17-20 | `event.target.enabled`, `event.target.type = "touch"`, `event.target.isKey` (the `eventType="touch"` path) | errors: `attempt to index field 'target' (a nil value)` |

With a valid `target`, all of these proceed normally (verified for swipe, spin,
button).

**Generated action commands (very common).** Nearly every
`App/<book>/commands/<page>/*.lua` opens with
`local event = params.event` then `local obj = event.target`. Roughly 25 files
in this repo do this, e.g. `interaction/commands/button/actWitch.lua:14`,
`interaction/commands/swipe/swipeAction.lua:14`,
`page/commands/timer/actPrint.lua:14`. Two things about them:

- The assignment itself never errors; `obj` is simply `nil`.
- Whether that matters depends on the hand-written body. `actWitch` only calls
  `native.showAlert`, so it works either way (verified: tap with and without
  `target` both played the alert). `interaction/commands/shake/shakeAction.lua`
  also ignores `obj`. But `keyboard/commands/page1/onN01.lua:23` calls
  `printKeys(event.target)`, and `printKeys` does `pairs(tbl)`, which raises
  `bad argument #1 to 'pairs' (table expected, got nil)` on `nil`. Verified.
  So generated commands that debug-print `target` do break without it.
- `commands/kwik/randomAction.lua:25` writes to `params.event.UI` directly, so it
  requires `params.event` to be a table at all (it fails separately on a nil
  `self.randomAnim`, which is an internal-state issue, not `target`).

**Canvas does not read it.** `layer_canvas.lua` uses `event.x` / `event.y` only,
verified — no `event.target` reference in the handler. So a canvas touch works
without `target`.

**`dmc_multitouch` sets it for you.** The touch callback does
`local obj = event.target` (`dmc_multitouch.lua:1131`) and builds its own relay
event with `target = obj` (`:1140-1145`), which is why drag/pinch/spin work once
the outer `touch` event carries a target.

Therefore: `target` is effectively **required**, and defaulting it to true is the
safe choice because (a) the interaction classes need it to locate their props,
and (b) a client that omits it cannot tell "worked" from "silently did nothing"
for the button case.

#### The `target` name collision

Two different things are both called `target`, and this is the most likely
source of confusion:

| Expression | Type | Example value |
|---|---|---|
| `event.target` | display object | the layer being dispatched to |
| `properties.target` | **string**, the layer name | `"kwkwitch"`, `"readMe/en"` |
| `layerProps.target` | string, the layer name | same |

Verified: `App.interaction.components.button.layers.readMe.en_button` declares
`properties.target = "readMe/en"`, and its sibling `eventType = "touch"`,
`actions.onTap = "actEn"`. Note `properties.target` can contain a slash for a
nested layer, and this is what the layers use to look up
`sceneGroup[self.properties.target]` — e.g. `layer_button.lua:10`. So
`UI.sceneGroup["readMe/en_button"]` is the display object while its own
`properties.target` is the string `"readMe/en"`.

### 2.3 `phase` and `id` are required for touch

`layer_drag.lua:67-128` branches on `event.phase` (`began`/`moved`/`ended`/
`cancelled`), and the dmc layer tracks touches by `event.id` in
`dmc.touches` / `dmc.touchStack` (`dmc_multitouch.lua:1126-1160`). A touch
request must therefore carry `phase` and `id`.

### 2.4 When `target` may be omitted

Only two cases, and both should be explicit in a request rather than inferred:

- `channel="tap"` on a button whose action command never touches `event.target`
  and which is not one of the classes above. Verified to still fire `actWitch`,
  so this is a legitimate optimization for a narrow test.
- `channel="touch"` for canvas freehand drawing. Verified `layer_canvas` ignores
  `target`.

Everything else — swipe, spin, shake, pinch, parallax, drag, `eventType="touch"`
buttons, and any generated command that prints `target` — needs it. The response
should therefore report whether `target` was set and fail loudly when a handler
raised because it was missing, rather than returning `success: true` on a
swallowed error.

---

## 3. Proposed endpoint

Follow the conventions in `SPEC_server.md`: a route added to the existing
`do*.lua` chain, returning a JSON string, errors carried in the body with HTTP
200.

### 3.1 Routes

```
POST /api/interaction/dispatch     body: one event
POST /api/interaction/sequence     body: ordered list of events (drag/swipe)
```

Using `POST` and an `/api/*` prefix keeps it clear of the project-path grammar
(`#args` branching in `doGet`/`doPost`) and clear of `serveSavedImage`, which
intercepts any GET ending in `.png`/`.jpg`/`.webp` (`index.lua:211`). Per
`SPEC_server.md` defect 6, `doPost` only processes **string** bodies, so the
request must be sent with a `Content-Type: application/json` header; the
`parsers.json` entry then decodes it.

### 3.2 Request body

There is no `universe` field. The `channel` determines both the target table and
the call (section 1.1).

```json
{
  "book": "interaction",
  "page": "button",
  "layer": "kwkwitch",
  "class": null,
  "channel": "tap",
  "numTaps": 1,
  "phase": null,
  "x": null,
  "y": null,
  "deltaX": null,
  "deltaY": null,
  "direction": null,
  "id": 1,
  "target": true,
  "settleMs": 0
}
```

| Field | Required | Meaning |
|---|---|---|
| `layer` | yes | the layer name. Resolved against `UI.sceneGroup` for interaction channels, or against `layerTable.objs` for editor channels. A nested layer uses the slash form, e.g. `"readMe/en"` |
| `channel` | yes | one of `tap`, `touch`, `swipe`, `accelerometer`, `release`, `select`, `alt`, `control`, `rightClick`. The full matrix is in section 1.1 |
| `class` | no | class name; selects the class child of a layer. Not a type declaration |
| `book` / `page` | no | if given, select them first (see 3.4 ordering) |
| `numTaps` | no | defaults to the layer's `properties.btaps` when available, else 1 |
| `phase` | for `touch` | `began`, `moved`, `ended`, `cancelled` |
| `x` / `y` | no | content coordinates; default to the object's `x`/`y` |
| `deltaX` / `deltaY` | no | convenience: end point relative to the object's position |
| `direction` | for `swipe` | `up`, `down`, `left`, `right` |
| `id` | no | touch id for multitouch bookkeeping, default 1 |
| `target` | no | inject `event.target = <resolved object>`; default `true` (see 2.2, 2.4). Set `false` to send the event with no target, which only canvas and simple-alert buttons tolerate |
| `settleMs` | no | delay before reading the response, for effects on a timer |

### 3.3 Resolution and dispatch

Resolution is driven by the channel's target type, then dispatch is a direct
lookup. There is no capability probing and no fallback, because the mapping in
section 1.1 is fixed:

```lua
local EDITOR_CHANNELS = { select=true, alt=true, control=true, rightClick=true }

local function targetTable(channel, harness)
  if EDITOR_CHANNELS[channel] then return harness.layerTable end
  return harness.UI.sceneGroup
end
```

1. Pick the table from `channel` (`layerTable` for editor channels,
   `UI.sceneGroup` for interaction channels).
2. Look up `layer` in that table, honoring `class` for editor selects via
   `layerTable.findObj` / `findClassObj` (`layerTable.lua:530-571`), which walk
   nested `childEntries` for slash paths.
3. If not found, fail with `{"success":false,"error":"layer not found"}`. Do not
   fall back to the other table: a channel/target mismatch is a caller bug and
   should be reported (for example `channel="select"` on a name that only exists
   in `sceneGroup`, or `channel="swipe"` on a name that only exists as a row).
4. For editor channels, set and then reset `layerTable.altDown` /
   `controlDown` around the dispatch, and restore `buttons.isLoaded` so a
   following `rightClick` is not swallowed.
5. Dispatch the call from the section 1.1 table and record it in `route`.

The editor path has one more precondition: `row:touch{phase="ended"}` reaches
`layerTableCommands`, which calls `setFillColor` on the selection. Verified that
on a row whose scene object is missing this raises
`attempt to call method 'setFillColor' (a nil value)` at
`layerTableCommands.lua:112`. Surface that error rather than reporting success.

### 3.4 Ordering preconditions (verified, same as SPEC_server.md 5.3.1)

1. **Page init first.** `layerTable.objs` and `UI.sceneGroup` are populated by
   the page store listener. On a cold simulator a layer lookup returns `null`.
   A dispatch request that carries `book`/`page` must perform the same selection
   the GET routes do, in the documented order: `/app` then `/<book>` then
   `/<book>/<page>`, waiting a frame between them.
2. **`GET /app` opens a native folder picker.** `doGet` dispatches
   `editor.selector.selectApp`, which blocks on a modal dialog; the request
   times out until a human clicks. Verified. The dispatch endpoint must not
   trigger `selectApp` implicitly; if the app is not selected, fail with an
   explicit error rather than blocking the render thread.
3. **Book switching can fail with a misleading error.** Verified:
   `GET /interaction/button` logged
   `ERROR showView book button not found in ... components.landscape.index` and
   raised a Lua error inside `selectLayerFilter.lua:92` on the first attempt;
   a later attempt on the same simulator succeeded. Treat a failed page
   selection as retryable, and re-check `UI.page` before dispatching.

### 3.5 Response

```json
{
  "success": true,
  "channel": "tap",
  "route": "scene:dispatchEvent:tap",
  "layer": "kwkwitch",
  "class": null,
  "numTaps": 1,
  "eventDispatched": true,
  "targetInjected": true,
  "stateBefore": {"x": 1344.5, "y": 589, "isSelected": false},
  "stateAfter":  {"x": 1344.5, "y": 589, "isSelected": true},
  "sceneEvents": ["actWitch"],
  "warnings": []
}
```

- `route` names the actual call used (`<target>:<call>`), so a caller can assert
  on the mechanism rather than only the outcome.
- `stateBefore`/`stateAfter` sample `x`, `y`, `alpha`, `xScale`, `yScale`,
  `rotation`, and for editor targets `isSelected`, so a drag or a select can be
  asserted.
- `sceneEvents` is captured by temporarily wrapping `UI.scene.dispatchEvent`,
  which is how the button firing was proven. This is the most useful assertion
  surface: it shows the interaction reached the action layer.
- `warnings` carries things like `"obj.on missing; channel release not
  dispatched"`, `"target suppressed; handler may not find its props"`, or
  `"settleMs applied"`.

### 3.6 Sequence form

For drag and pinch one event is not enough. `POST /api/interaction/sequence`
takes `{"events": [ ... ]}` with the same per-event shape, dispatched in order
with an optional `stepMs` between them. The response is the per-step list plus
the aggregate `stateBefore`/`stateAfter`, so a drag can be asserted as
`finalX != initialX`.

---

## 4. Reference implementation sketch

```lua
local EDITOR_CHANNELS = { select = true, alt = true, control = true, rightClick = true }

local function sampleState(obj)
  local s = { x = obj.x, y = obj.y, alpha = obj.alpha,
              xScale = obj.xScale, yScale = obj.yScale, rotation = obj.rotation,
              isSelected = obj.isSelected }
  return s
end

local function withSceneEventCapture(scene, fn)
  local seen, orig = {}, scene.dispatchEvent
  scene.dispatchEvent = function(self, params)
    seen[#seen + 1] = tostring(params.name)
    return orig(self, params)
  end
  local ok, err = pcall(fn)
  scene.dispatchEvent = orig
  return seen, ok, err
end

-- channel -> target table. No probing, no fallback.
local function resolveTarget(payload, harness)
  local isEditor = EDITOR_CHANNELS[payload.channel] == true
  if isEditor then
    local rows = harness.layerTable.objs
    local row = payload.class
      and harness.layerTable.findClassObj(
            harness.layerTable.findObj(rows, { payload.layer }, 1), payload.class)
      or  harness.layerTable.findObj(rows, { payload.layer }, 1)
    return row, "editor", harness.layerTable
  end
  return harness.UI.sceneGroup[payload.layer], "scene", nil
end

function M.dispatch(payload, harness)
  local UI = harness.UI
  local obj, target, rowTable = resolveTarget(payload, harness)
  if not obj then
    return { success = false,
             error = "layer not found for channel '" .. tostring(payload.channel)
                     .. "': " .. tostring(payload.layer) }
  end

  local inject = payload.target ~= false
  -- editor state that the dispatch reads at call time
  local prevAlt, prevCtrl, prevLoaded
  if target == "editor" then
    prevAlt, prevCtrl, prevLoaded = rowTable.altDown, rowTable.controlDown,
                                    require(kwikGlobal.ROOT.."editor.parts.buttons").isLoaded
    rowTable.altDown    = payload.channel == "alt"
    rowTable.controlDown = payload.channel == "control"
    -- rightClick is swallowed if a menu is already loaded
    require(kwikGlobal.ROOT.."editor.parts.buttons").isLoaded = false
  end

  local before = sampleState(obj)
  local route
  local seen, ok, err = withSceneEventCapture(UI.scene, function()
    local ch = payload.channel
    if ch == "select" or ch == "alt" or ch == "control" then
      route = "editor:row.touch"
      obj:touch{ phase = "ended" }
    elseif ch == "rightClick" then
      route = "editor:row.dispatchEvent:mouse"
      obj:dispatchEvent{ name = "mouse", target = inject and obj or nil,
                         isSecondaryButtonDown = true,
                         x = payload.x or obj.x, y = payload.y or obj.y }
    elseif ch == "tap" then
      route = "scene:dispatchEvent:tap"
      obj:dispatchEvent{ name = "tap", target = inject and obj or nil,
                         numTaps = payload.numTaps or 1 }
    elseif ch == "touch" then
      route = "scene:dispatchEvent:touch"
      obj:dispatchEvent{ name = "touch", phase = payload.phase,
                         target = inject and obj or nil, id = payload.id or 1,
                         x = payload.x or obj.x, y = payload.y or obj.y }
    elseif ch == "swipe" then
      route = "scene:dispatchEvent:swipe"
      obj:dispatchEvent{ name = "swipe", phase = "ended",
                         direction = payload.direction or "left",
                         target = inject and obj or nil }
    elseif ch == "accelerometer" then
      route = "scene:dispatchEvent:accelerometer"
      obj:dispatchEvent{ name = "accelerometer", target = inject and obj or nil,
                         xGravity = payload.xGravity or 0,
                         yGravity = payload.yGravity or 0,
                         zGravity = payload.zGravity or 0 }
    elseif ch == "release" then
      if obj.on == nil then error("obj.on missing; not a widget button") end
      route = "scene:obj.on"
      obj.on({ target = inject and obj or nil })
    else
      error("unsupported channel: " .. tostring(ch))
    end
  end)

  if target == "editor" then
    rowTable.altDown, rowTable.controlDown = prevAlt, prevCtrl
    require(kwikGlobal.ROOT.."editor.parts.buttons").isLoaded = prevLoaded
  end

  local warnings = {}
  if not inject then
    warnings[#warnings + 1] = "target suppressed; handler may not find its props"
  end

  return { success = ok, channel = payload.channel, route = route,
           layer = payload.layer, class = payload.class,
           numTaps = payload.numTaps, eventDispatched = ok,
           targetInjected = inject,
           stateBefore = before, stateAfter = sampleState(obj),
           sceneEvents = seen, warnings = warnings,
           error = ok and nil or tostring(err) }
end
```

Note the deliberate choice: editor channels reset `altDown`/`controlDown` and
`buttons.isLoaded` around the call, so a sequence of dispatches does not inherit
the previous one's modifier state. Without that, a `rightClick` following a
`rightClick` is swallowed by the `isLoaded` toggle (verified behavior in
`buttons:showContextMenu`), and a `control` would leak multi-select into the
next request.

### 4.1 Why `withSceneEventCapture` matters

It converts "did something happen?" into a checkable list. For the tap button it
returns `{"actWitch"}`, which proves the tap reached the action layer rather
than merely reaching the listener. A `[]` result means the event was silent,
which is the exact failure mode of `channel="touch"` on a tap-type button and of
the wrong universe.

---

## 5. Guardrails

These follow from the verified behaviors; each one prevents a silent pass.

1. **Never treat silence as success.** A `dispatchEvent` returns without error
   even when nothing listened. Require a non-empty `sceneEvents` (or an
   explicit `expectNoEvents: true`) or the response is not evidence.
2. **Never call `obj:touch{}` on a scene object.** Verified to error. The
   channel decides the target table (section 1.1); if the layer name is not in
   that table, report an explicit error instead of probing the other table or
   silently falling back to another call.
3. **Inject `target` by default.** `dispatchEvent` never fills it in, and the
   seven interaction classes plus `eventType="touch"` buttons resolve their own
   props through `event.target`, so omitting it raises instead of silently doing
   nothing (section 2.2). Only canvas and alert-only buttons tolerate its
   absence (section 2.4). Also set `numTaps` on every tap.
4. **Reset editor modifier state around every dispatch.** `altDown`,
   `controlDown`, and `buttons.isLoaded` are read at call time and are shared
   across requests, so a leaked value changes the next dispatch's behavior
   (section 4).
5. **Do not let the endpoint select the app.** It blocks on a modal. Return an
   error and let the caller decide.
6. **Respect the resource watcher.** `POST /api/layout` writes into a watched
   folder and can restart the simulator mid-request (`SPEC_server.md` defect 22).
   The dispatch endpoint mutates live state and is even more exposed, so it must
   run with `Scripts/startSolar2D.command --refresh-off`.
7. **Keep the request on one thread of state.** The handler runs inside
   `enterFrame`; a long sequence blocks rendering. Cap `events` and `stepMs`.
8. **Report the channel and route.** Callers should be able to assert on the
   mechanism, and a channel pointed at the wrong layer name is the most likely
   integration bug.

---

## 6. What this must fix in the test spec

`Solar2D/Test/SPEC_interaction_test.md` needs these corrections once the
endpoint exists, so the two documents agree:

1. Section 4.4 row for Canvas: replace `obj:touch{phase=...}` with
   `obj:dispatchEvent{name="touch", phase=..., x=..., y=...}`. Confirmed that no
   canvas layer defines a `touch` method.
2. Section 1 table: `obj:touch{phase="ended"}` should be scoped to **editor
   rows only**, with a note that scene objects have no such method and that
   `helper.selectEntries`/`helper.clickAsset` rely on it being defined on the
   table rows they target.
3. Section 2, the `Selection and click` and `Buttons, props, assets` blocks:
   note that `helper.selectEntries` and `helper.clickAsset` call
   `v:touch{phase="ended"}`, which errors on any row lacking a `touch` method, so
   those helpers are not safe against arbitrary tables.
4. Add the tap contract from section 2.2 above (`numTaps`, `target`) and the
   touch contract (`phase`, `id`) as explicit requirements for generated tests.

---

## 7. Acceptance checklist

Run against `interaction/button`, `interaction/drag`, `interaction/canvas`:

- [ ] `channel="tap"` on `kwkwitch` with `target` set returns `sceneEvents`
      containing `actWitch` and the action command runs.
- [ ] The same tap with `target: false` still fires `actWitch` (the command is an
      alert only), proving the field is what controls injection and that this
      narrow case is the documented exception rather than the default.
- [ ] `channel="release"` on `readMe/en_button` with `target` set runs its
      action (`hello|English`); with `target: false` it raises
      `attempt to index field 'target' (a nil value)` at `layer_button.lua:17`,
      and the response reports that error instead of `success: true`.
- [ ] `channel="swipe"` on an object with a `.swipe` field succeeds with `target`
      and fails with `attempt to index local 'props' (a nil value)` without it.
- [ ] `channel="spin"` fails without `target` with
      `attempt to index local 'target' (a nil value)` at `layer_spin.lua:9`.
- [ ] `channel="touch"` on a canvas layer is accepted and produces no Lua error
      both with and without `target`.
- [ ] `numTaps=2` on the same button returns an empty `sceneEvents` (filtered by
      `btaps`), proving the field is honored.
- [ ] `channel="release"` on `readMe/en_button` runs its action; the response
      shows `route="scene.obj.on"`.
- [ ] `channel="touch"` on `ellipse_0` (drag page) produces movement, so
      `stateAfter.x != stateBefore.x`.
- [ ] `channel="touch"` on a canvas layer is accepted and produces no Lua error.
- [ ] `channel="touch"` on a tap-type button returns an empty `sceneEvents`, and
      the caller can tell that apart from success.
- [ ] `channel="select"` on `kwkwitch` sets `UI.editor.currentLayer` to
      `kwkwitch`, and the response records `route="editor:row.touch"`.
- [ ] `channel="rightClick"` on a row that is already selected populates
      `buttons.contextMenuOptions.layer`; on an unselected row it does not, and
      the response says so rather than reporting success.
- [ ] Two consecutive `rightClick` dispatches both open the menu, proving
      `buttons.isLoaded` is reset between calls.
- [ ] `channel="control"` does not leak `controlDown` into the next request.
- [ ] A channel whose target type does not match the layer name (for example
      `channel="swipe"` on a name that exists only as an editor row) fails with
      an explicit error, not a Lua traceback.
- [ ] An unknown channel value is rejected explicitly rather than silently
      succeeding.
- [ ] With the simulator cold, a request naming `book`/`page` selects them, then
      dispatches, in that order, and reports the ordering in `warnings` if it had
      to wait.
- [ ] `GET /app` is never triggered implicitly; an unselected app yields an
      error rather than a hung request.

---

## 8. Test section: the `button` page, driven for kwik-CLI

This is the concrete test plan for the endpoint, using the `interaction/button`
page, in the shape the CLI can actually run. Everything in sections 1-7 was
verified against this page.

### 8.1 The reference page

`Solar2D/App/interaction/components/button/layers/` holds the two buttons and
the target they share:

| Scene object | Registered as | `eventType` | Channel that fires it | Action |
|---|---|---|---|---|
| `kwkwitch` | `kwkwitch_button.lua`, `class={ "button" }`, `properties.target = "kwkwitch"`, `btaps = 1` | `"tap"` | `tap` | `onTap = "actWitch"` -> `native.showAlert("action","witch")` |
| `readMe/en` | `readMe/en_button.lua`, nested, `properties.target = "readMe/en"` (a slash name) | `"touch"` | `release` | `onTap = "actEn"` -> `native.showAlert("hello","English")` |

Also present, useful as negative controls: `kwkcover`, `kwkmask`, `Candice`,
`langTxt`, `over`, and the nested `readMe/{en,ja,pt,sp}`.

Note `readMe/en`'s `over = "over"` field is a **layer name**, not a boolean. That
is why `channel="tap"` is wrong for it: the `eventType="touch"` path builds a
`widget.newButton` and the action is wired to `onRelease`, exposed as `obj.on`.
`dispatchEvent{name="touch"}` does nothing (verified). This pair is the reason
the endpoint needs a separate `release` channel.

### 8.2 kwik-CLI does not have an HTTP request verb yet

Required, and currently missing. Verified in `kwik5-CLI`:

- `host/http.go` exposes exactly one function,
  `kwik.http.download(url, dest, opts)` (`httpDownloadFn`), which does a GET and
  writes the body to a **file**. It cannot POST, cannot set a request body, and
  returns `{sha256, bytes}` rather than the response text. It is used only by
  `new.lua` and `update.lua` for the exporter `.ccx`.
- `host/` has no `request`, `post`, or `get` binding, and no Lua command uses one.
- `kwik run --editor` (`lua/lib/editor.lua`, ported from
  `Scripts/startSolar2D.command`) sets the skin, `scale`, and the
  resource-refresh flag, then launches the Simulator. It does **not** write
  `unitTest` or `httpServer` into `main.lua`; a fresh project from the template
  has `httpServer = false` (`test/MyBook/Solar2D/main.lua:22`). Confirmed by
  grep: no CLI code reads or writes those two fields.

So there are two prerequisites before any test below can run:

1. **A host binding plus a verb.** Add a generic request alongside `download`,
   e.g. `kwik.http.request(method, url, {body=, headers=}) -> {status, body}`,
   and a `kwik test` / `kwik request` subcommand that exposes it. Note
   `download` already does a 10-minute-timeout GET, so the Go plumbing exists;
   what is missing is the method, body, and returning the body to Lua.
2. **A way to enable the server.** Either a `kwik run --editor` flag that sets
   `httpServer = true` in `main.lua` before launching, or an explicit
   `kwik request` that fails with a clear message when port 9090 is closed. Do
   not have the CLI toggle it silently: `main.lua` is user-owned.

### 8.3 Test requests

Each block is the request body for
`POST /api/interaction/dispatch`, plus the assertion. `Content-Type` must be
`application/json` (`doPost` only parses string bodies). Every request assumes
the button page is current; see 8.4.

**T1 - tap fires the tap button.** Proves the primary path and the `sceneEvents`
surface.

```json
{"layer":"kwkwitch","channel":"tap","numTaps":1}
```

Assert: `success`, `route == "scene:dispatchEvent:tap"`,
`sceneEvents` contains `actWitch`.

**T2 - `numTaps` is honored.** `kwkwitch_button.lua` sets `btaps = 1`.

```json
{"layer":"kwkwitch","channel":"tap","numTaps":2}
```

Assert: `success`, `sceneEvents` is empty. This is the negative case that shows
the field is not ignored.

**T3 - release fires the touch button.** Different channel, different code path
(`obj.on`, not a listener).

```json
{"layer":"readMe/en","channel":"release"}
```

Assert: `success`, `route == "scene:obj.on"`, `sceneEvents` contains `actEn`.

**T4 - tap on the touch button is silent.** The mistake this endpoint exists to
prevent.

```json
{"layer":"readMe/en","channel":"tap"}
```

Assert: `success` is reported, `sceneEvents` is empty, and the response is
distinguishable from T1/T3 (either `warnings` names the likely cause, or the
caller is required to pass `expectNoEvents`). A bare `success` here would be a
false pass.

**T5 - the nested layer name is the slash form.** Guards the addressing rule.

```json
{"layer":"readMe/en_button","channel":"release"}
```

Assert: either it resolves to the same object as T3 (verified: `readMe/en` and
`readMe/en_button` are the same display object in `sceneGroup`), or it fails with
a clear "layer not found" - but it must not silently succeed against a different
object. Decide and document which; the reference has both keys pointing at one
object, which is a trap.

**T6 - target is injected by default.**

```json
{"layer":"kwkwitch","channel":"tap","numTaps":1,"target":false}
```

Assert: `targetInjected == false`, `sceneEvents` still contains `actWitch`
(`actWitch.lua` only calls `showAlert`, so it tolerates a nil target). Contrast
with T7.

**T7 - target=false breaks the release path.** This is the assertion that makes
T6's exception meaningful.

```json
{"layer":"readMe/en","channel":"release","target":false}
```

Assert: `success == false`, and `error` names `layer_button.lua:17`
(`attempt to index field 'target' (a nil value)`). `layer_button.lua:17` reads
`event.target.enabled`.

**T8 - editor select on the same page.** Exercises the editor channels against
the same reference, so one page covers both target types.

```json
{"layer":"kwkwitch","channel":"select"}
```

Assert: `route == "editor:row.touch"`, `stateBefore.isSelected !=
stateAfter.isSelected` (select toggles), and `UI.editor.currentLayer ==
"kwkwitch"` after the call.

**T9 - right click needs a prior selection.** Encodes the verified precondition.

```json
{"layer":"kwkwitch","channel":"rightClick"}
```

Assert: fails or warns explicitly when the row was not selected. Then repeat
after T8 and assert `buttons.contextMenuOptions.layer == "kwkwitch"`.

**T10 - right click twice.** Guards the `isLoaded` toggle.

Run T9 twice in the same sequence. Assert: both populate
`contextMenuOptions`, proving `buttons.isLoaded` is reset between dispatches.

**T11 - unknown channel is rejected.**

```json
{"layer":"kwkwitch","channel":"mouse"}
```

Assert: `success == false` with an explicit unsupported-channel error. (The
draft listed `mouse` as a channel; section 2 shows it does nothing on a scene
object, so it was removed.)

### 8.4 Preconditions for every test

1. Start the simulator on the button page: `env.book = "interaction"`,
   `env.page = "button"`, `httpServer = true`, then
   `Scripts/startSolar2D.command --singleton --refresh-off`. Reuse the existing
   script rather than `kwik run --editor` until the flag exists (8.2). Run with
   the refresh watcher off, or a save can restart the Simulator mid-request
   (`SPEC_server.md` defect 22).
2. Wait for `Pegasus is up on 0.0.0.0:9090` in the log before the first request.
3. **Render the page before any layer request.** On a cold simulator
   `layerTable.objs` and the layer lookup are empty and the request returns
   `null` (`SPEC_server.md` 5.3.1). A single `GET /interaction/button` first is
   enough; verified.
4. `GET /app` opens a native folder picker and blocks the request until a human
   clicks. The test harness must never trigger it; if the app is not selected,
   report that as an environment error, not a test failure.
5. Book/page switching can raise inside `selectLayerFilter.lua:92` on the first
   attempt and succeed on retry (verified). Treat a failed page selection as
   retryable.
6. The `button` page has no `ellipse_0` or `rect_0`; those names in the drag and
   canvas specs are different pages.

### 8.5 Where these specs should live

Two homes, and they should not be conflated:

- **`kwik5-CLI/test/specs/interaction/`** already has `button_spec.lua` and
  `interaction_support.lua`, but those build the page from scratch with
  `kwik page add` / `kwik layer add` / `kwik command add` and assert on generated
  files. The endpoint tests are different: they need a **live** simulator on a
  **reference** project, they are not hermetic, and they mutate the running app.
  Put them in their own file, e.g. `test/specs/interaction/dispatch_spec.lua`,
  with its own support module, and mark them so a bare `kwik test` can skip them
  when no simulator is running.
- **The sample-books repo** is where the Simulator actually runs, so the
  reference names (`kwkwitch`, `readMe/en`) and the page precondition belong
  here, next to `SPEC_interaction_test.md`. The CLI spec should reference them by
  name rather than duplicating the table in 8.1.

Until 8.2 lands, T1-T11 can be run by hand with the Python one-liners used to
verify sections 1-7 (`POST` to `/hprint` for introspection, `urllib` for the
`api` routes), and that is the suggested interim harness.

---

## 9. Editor-table patterns

Section 8 covers scene-object interactions on the `button` page. This section
covers the other half: dispatching into the editor's own tables, as
`SPEC_interaction_test.md` does with `helper.*`. Section 1.1 gives the calls;
this gives the patterns, the table inventory, and the traps.

All new rows below were verified on the live simulator with the `interaction`
book.

### 9.0 Table inventory

Resolved module paths, and what each table's rows expose:

| Key | Module | Rows | Row method | Notes |
|---|---|---|---|---|
| `layerTable` | `editor.parts.layerTable` | 14 on `button` | `touch` | layer rows plus one row per class |
| `bookTable` | `editor.parts.bookTable` | 15 | `touch` | one row per book |
| `pageTable` | `editor.parts.pageTable` | 10 | **`tap`** | one row per page of the current book |
| `assetTable` | `editor.asset.assetTable` | 0 on `button` | not inspected | empty unless assets are read for the page |
| `variableTable` | `editor.variable.variableTable` | 0 on `button` | not inspected | non-zero on `page/variable` |
| `timerTable` | `editor.timer.timerTable` | 0 on `button` | not inspected | non-zero on `page/timer` |
| `groupTable` | `editor.group.groupTable` | 0 on `button` | not inspected | non-zero on `page/group` |
| `classProps` | `editor.parts.classProps` | 15 | n/a | property rows, not selectable targets |
| `actionTable`, `commandbox` | `editor.action.*` | -1 (not loaded) | n/a | only populated once the action editor is open |
| `assetsSelector` | `editor.parts.selectors` (`harness.selectors`) | 5 | `onClick` | one row per tab: Audio, Particles, Sprite, SyncText, Video |
| `componentSelector` | `editor.parts.selectors` | 6 | `onClick` | Layer, Audio, Group, Timer, Var, Joint |
| `pageSelector` | `editor.parts.selectors` (`projectPageSelector`) | 5 | `onClick` | book, page, `main.lua` |

`-1` means `objs` is `nil`: the table exists but was never rendered. A request
against it must fail with "table not loaded", not "layer not found".

### 9.1 Pattern: select a top-level layer

```json
{"table":"layerTable","layer":"kwkwitch","channel":"select"}
```

Row index 2 on `button` (`layer="kwkwitch"`, `class=""`). Verified: raises no
error and sets `UI.editor.currentLayer = "kwkwitch"`.

### 9.2 Pattern: select a class child

```json
{"table":"layerTable","layer":"kwkwitch","class":"button","channel":"select"}
```

Row index 3. Verified. Selecting the class row leaves
`UI.editor.currentLayer = "kwkwitch"`, the same as 9.1; the class is carried in
the row's own `class` field. To observe the class, read the row's `class`, not
`currentLayer`. (`currentClass` was empty in both cases.)

### 9.3 Pattern: select a nested layer and its class

Nested rows carry a tree-drawing prefix in `text` and a `parentObj`:

| Row | `text` | `layer` | `parentObj.layer` | `getLayerPath` |
|---|---|---|---|---|
| `readMe` | `readMe` | `readMe` | nil | `readMe` |
| `readMe/en` (layer) | `├ en` | `en` | `readMe` | `readMe/en` |
| `readMe/en` (class `button`) | nil | `en` | `readMe` | `readMe/en` |
| `readMe/sp` | `└ sp` | `sp` | `readMe` | `readMe/sp` |

```json
{"table":"layerTable","layer":"readMe/en","channel":"select"}
{"table":"layerTable","layer":"readMe/en","class":"button","channel":"select"}
```

**Trap, verified:** these two produce *different* names, and neither is the full
path in the layer case:

| Selection | `currentLayer` after |
|---|---|
| top-level layer | `kwkwitch` |
| top-level class | `kwkwitch` |
| nested layer (`├ en`) | **`en`** |
| nested class | **`readMe/en`** |

So selecting a nested *layer* row sets a bare name while selecting its nested
*class* row sets the full path. Any assert on `currentLayer` must expect
`"en"` in the first case and `"readMe/en"` in the second. Use
`util.getLayerPath(row)` when the full path is what you want.

**Trap, resolved:** address a nested row by its path, not its `text`.
`findObj(objs, {layer}, 1)` compares `obj.layer`, which is `en`, so pass the
segments (`{"readMe","en"}` or the slash form the endpoint splits) rather than
`"├ en"`. `helper.selectLayer` avoids the issue because it matches on `text` for
top-level rows only.

### 9.4 Pattern: multi-select

```json
{"table":"layerTable","layer":"kwkcover","channel":"control"}
```

then a second request for `kwkmask`. Verified: after both,
`layerTable.selections` has 2 entries and both rows have `isSelected == true`.
`control` is `select` plus the flag, so a sequence of `control` requests builds a
multi-selection and a plain `select` collapses it.

The single-request form cannot express multi-select; that is what
`POST /api/interaction/sequence` is for, with `channel="control"` per step and
`controlDown` held across the run rather than reset per step.

### 9.5 Pattern: right-click any table

Verified for `layerTable` (section 2.0), and now also for `pageTable` and
`bookTable`: `row:dispatchEvent{name="mouse", isSecondaryButtonDown=true}`
populates `buttons.contextMenuOptions` on all three. Both `pageTable` and
`bookTable` have the `mouseHandler` that `selectors.mouseHandler` provides.

```json
{"table":"pageTable","layer":"swipe","channel":"rightClick"}
```

Precondition unchanged: the row must already be selected. Reset
`buttons.isLoaded = false` between right-clicks or the second is swallowed.

Note `contextMenuOptions.layer` is nil for page and book rows; the menu's
identity for those tables comes from other fields. Do not assert on `.layer`
outside `layerTable`.

### 9.6 Pattern: switch page by tapping a page row

```json
{"table":"pageTable","layer":"shake","channel":"tap"}
```

Verified to change `UI.page` from `swipe` to `shake`. **It is asynchronous:**
immediately after the call `UI.page` is still the old value; the new page
appears after the scene transition. This is why the request schema needs
`settleMs` with a non-zero default for editor `tap` on `pageTable` (and for
`bookTable`, which goes through the same store path).

Sequence to assert:

1. `{"table":"pageTable","layer":"shake","channel":"tap","settleMs":1500}`
2. read `UI.page` -> `"shake"`
3. re-render `layerTable` if the next request needs layer rows (the layer store
   repopulates on page change, so `layerTable.objs` is briefly nil).

`SPEC_interaction_test.md` already notes the timer-based flow for pages; this is
the server-side equivalent.

### 9.7 Pattern: what is not reachable

Recorded so these do not become silent passes:

- **Canvas.** `interaction/canvas` declares `bigCandice` with
  `class={ "canvas" }`, and `layer_canvas.lua:didShow` registers
  `obj:addEventListener("touch", ...)` on `self.obj`. But in this environment
  neither `sceneGroup["bigCandice"]` nor `sceneGroup["painting"]` carries a
  `canvas` field, so `lineTable` / `linePoints` (the stroke state the spec wants
  to assert on) are unreachable: `getmetatable` on the scene object returns a
  function, and a probe of every `UI.layers` entry found no canvas instance.
  `layer_canvas:setCanvas` has **no caller** anywhere in the plugin. Until that
  is resolved, a canvas test can assert only that the dispatch is accepted, not
  that a stroke was recorded.
- **`assetTable`, `variableTable`, `timerTable`, `groupTable`.** Empty on the
  `button` page; use `page/variable`, `page/timer`, `page/group` and a page with
  assets, and inspect their row methods first (9.0) before writing a
  `channel="tap"` or `"select"` request.
- **Action editor tables** (`actionTable`, `commandbox`,
  `actionCommandPropsTable`) are only populated after
  `editor.selector.selectAction`. Not reachable from a cold `button` page.

### 9.8 Request schema addition

Sections 8 and 9 together mean the request needs a `table` key, since
`layerTable` is no longer the only target:

| Field | Required | Meaning |
|---|---|---|
| `table` | no | editor table key: `layerTable` (default), `bookTable`, `pageTable`, `assetTable`, `variableTable`, `timerTable`, `groupTable`, plus the selector bars `assetsSelector`, `componentSelector`, `pageSelector` (9.10). Ignored for scene-object channels |
| `layer` | yes | the row to match: a layer name for `layerTable`, a book name, a page name, etc. For nested layers, the slash path or segments |
| `channel` | yes | as in section 1.1, plus editor `tap` (9.6) |

`table` is not the same mistake as `universe`: it names a user-visible list
("which table"), whereas `universe` named an internal object type. Two different
tables with rows of the same name are a real ambiguity, so it has to be sayable
— but it can default to `layerTable`, which is the common case and the only one
`SPEC_interaction_test.md` uses for selection.

### 9.10 Selector tabs (D15)

The three selector bars switch which table a panel shows, and their rows are
**tabs**, not items. They are addressed like any editor table:

```json
{"channel": "select", "table": "assetsSelector", "layer": "Audio"}
```

`layer` is the tab, and it answers to three names, tried in order:

| name | example | where it comes from |
|---|---|---|
| the label | `Audio` | `row.text` — what a reader sees on the button |
| the store | `audios` | `row.store` — the nanostore the tab opens |
| the command | `selectVideoAsset` | `row.command` — the event the tab dispatches |

A miss names the bar and lists its tabs (`tab not found in assetsSelector:
Layer (tabs: Audio, Particles, Sprite, SyncText, Video)`), so a wrong spelling
is a diagnosis.

**Why the endpoint synthesises the call.** `row:tap` is assigned in
`selectorBase.lua`'s `show()` and removed in `hide()`, so a bar nobody has
opened carries no row method and `dispatchEditor` would answer *"row has
neither a touch nor a tap method"* for a tab plainly on screen. `pickTab`
therefore returns a row whose `tap` performs the two calls the widget's own
handler performs: `selector:show()` then `selector:onClick(true, store)`, or —
for a tab with no store — `editor.selector.<command>` with `show = true`.

**Why it matters for `assetTable`.** §9.0 records `assetTable` as *"0 on
`button`; empty unless assets are read for the page"*, and `assetsSelector`'s
`onClick` is the only thing that reads them (`controller:read`, then
`assetStore:set`). Selecting a tab is what fills the table, which is why a cold
page previously had no way to address an asset row at all.

Nothing is persisted by a tab select: `changed` stays `false`, because a
selection prepares editor state and Save writes it (D3).

### 9.9 Test requests to add alongside T1-T11

**T12 - select a top-level layer row.**

```json
{"table":"layerTable","layer":"kwkwitch","channel":"select"}
```

Assert: `route == "editor:row.touch"`, `currentLayer == "kwkwitch"`.

**T13 - select a class child.**

```json
{"table":"layerTable","layer":"kwkwitch","class":"button","channel":"select"}
```

Assert: no error, `currentLayer == "kwkwitch"` (unchanged), and the resolved row's
`class == "button"`.

**T14 - nested layer vs nested class naming.** The regression guard for 9.3.

```json
{"table":"layerTable","layer":"readMe/en","channel":"select"}
{"table":"layerTable","layer":"readMe/en","class":"button","channel":"select"}
```

Assert: first sets `currentLayer == "en"`, second sets
`currentLayer == "readMe/en"`. If these ever agree, the addressing changed.

**T15 - multi-select via sequence.**

```json
{"events":[
  {"table":"layerTable","layer":"kwkcover","channel":"control"},
  {"table":"layerTable","layer":"kwkmask","channel":"control"}
]}
```

Assert: `#layerTable.selections == 2`, both rows `isSelected`.

**T16 - `tap` picks the right row method per table.**

```json
{"table":"pageTable","layer":"shake","channel":"tap","settleMs":1500}
```

Assert: `route` names whichever of `row.tap` / `row.touch` was used (verified:
`tap` for `pageTable`), and after `settleMs` `UI.page == "shake"`.

**T17 - right-click a non-layer table.**

```json
{"table":"pageTable","layer":"swipe","channel":"rightClick"}
```

Assert: `contextMenuOptions` is populated, and the response does not claim a
`.layer` for a page row.

**T18 - an unrendered table fails explicitly.**

```json
{"table":"actionTable","layer":"eventOne","channel":"select"}
```

Assert: `success == false` with "table not loaded", distinct from "layer not
found". This is the guard against a silent pass on `objs == nil`.
