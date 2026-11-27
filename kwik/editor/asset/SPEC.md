# Kwik Editor — Asset Subsystem Spec

Desired behaviour for `kwik/editor/asset/` (the folder, the asset model, and the code that keeps
them in step). It is the editor half of the contract the `kwik` CLI implements as `kwik asset`
(see `SPEC.md §23` in `kwik5-CLI`); the two must agree on `<book>/assets/model.lua` and on which
class property names which asset.

Companion to `kwik/server/SPEC_interaction_endpoint.md`, which is the other place the editor and
the CLI meet. Like that one, this document is written against the **coded** behaviour, names the
lines that produce it, and keeps an explicit list of what is missing.

The older `asset/readme.md` in this folder describes the intended 2019 layout (a per-page
`assets/index.json`, `models/assets/index.json`); the editor now writes `assets/model.lua`, so
this document supersedes it where they differ.

### Implementation status

| Area | State |
| --- | --- |
| `assetHelper.scanAssetFolders` / `readAsset*` | works, with defects (4.1) |
| `assetHelper.loadAssetModel` / `buildMap` | works, but destroys a broken `model.lua` (4.2) |
| App Support cache | **removed** — re-scan on read (Q6, §4.3) |
| `controller:read` | works (scan + merge) |
| `controller:updateAsset` | **broken** — dead audio branch, wrong property level, one section only (5.5) |
| `controller:renderAssets` | **destructive** — re-renders the file from a template that carries only `videos` (5.2) |
| asset trash (`isDelete`) | **not implemented** for assets (6.4) |
| import a media file | **not implemented** (6.5) |
| check (broken links / inconsistency) | **not implemented** (7.1) |
| reconcile from scenes/class files (`sync`) | **not implemented** (7.2) |
| editor write-disable when the CLI owns the file | **not implemented** (5.7) |
| tests | all `xtest_*` (disabled), with a hardcoded dead path (9) |

The defects, traced 2026-09-30:

1. `updateAsset` (`asset/index.lua:110`) branches on `class == nil` for audio, but the only caller
   (`renderAssets`) always passes a class string — and the branch's own `local path = class.."s"`
   would raise on a nil `class` anyway. The branch is unreachable and dead.
2. `updateAsset` reads the file name from `model.filename` / `model.url`, while the class model
   carries it at `model.properties.filename` / `model.properties.url` (`getModelFrom` in
   `scripts/commands.lua:777`). Real saves therefore record `name = ""` (and a duplicate entry).
3. `renderAssets` (`controller/index.lua:243`) calls
   `util.saveLua("resources/template/assets/model.lua", …, UI.editor.assets)`, i.e. it
   **regenerates the whole file** from one template. That template
   (`resources/template/assets/model.lua`) has hardcoded `audios = {}, sprites = {}` and iterates
   **only `videos`** — `particles`, `syncs`, `www`, `images`, `fonts` and `thumbnails` are dropped
   outright, and it has never contained them (`git log --all -- resources/template/assets/model.lua`
   shows the same body since the first commit).
4. The triggering set is `scripts/commands.lua:1008`:
   `{"audio", "video", "sprite", "particles", "www", "thumbnail", "font"}` — it names `www` (the
   class is `web`), and omits `sync` and `video_png`.
5. `loadAssetModel` (`assetHelper.lua:263`) `pcall(require, …)`s the book's `model.lua`; on failure
   it **writes a default over it** — a different shape from the writer template — and loses the
   original.
6. No reconcile exists. The disabled test `xtest_edit_index_manually` in
   `Solar2D/Test/asset/suite_assets.lua` says the intent was *"verify: assets/model.lua is updated
   out of the modification of index.lua"*; it was never built. `kwik asset sync` is the CLI's
   answer to the same requirement.

## 1. Scope

In scope: discovering media under `App/<book>/assets/`, recording which page/layer uses which file
in `App/<book>/assets/model.lua`, binding that file to a layer class (or an audio page component),
and unlinking/removing it.

Out of scope: creating a layer, choosing a class, geometry, the `imagePath` mechanism for image
layers (those are the layer/`new_image` paths, not the asset subsystem). `assets/images/<page>` is
handled by the layer exporter path; this document covers the *media* folders.

## 2. The asset model

### 2.1 Location and ownership

`App/<book>/assets/model.lua`. It is **editor-only metadata**: no runtime module requires it
(`App.<book>.assets.model` is required only from `assetHelper.loadAssetModel`). The kwik CLI reads
and writes the same file, so it must stay human-readable, diffable Lua and it must tolerate
external edits.

### 2.2 Sections

| Section | Folder under `assets/` | Notes |
| --- | --- | --- |
| `audios` | `audios/short`, `audios/long` | page-level components (6.6) |
| `syncs` | `audios/sync` | sentence-sync audio (6.6) |
| `videos` | `videos` | `.mp4`, `.mov`, … |
| `particles` | `particles` | the `.json`/`.lua` emitter; the `.png` texture is a sibling |
| `sprites` | `sprites` | the sheet texture (`.png`) |
| `www` | `www` | web assets |
| `images`, `fonts`, `thumbnails` | `images/<page>`, `fonts`, `thumbnails` | **live, CLI-populated**: the CLI writes the file list, the editor preserves it and gains each section's behaviour later (Q1). Until then they are entries with `links = {}` |

`splitAudios` currently decides sync-vs-short/long by `entry.path:find("sync")`, a substring test
over the whole path; it must test the path segment (`audios/sync`), not any occurrence of `sync`.

### 2.3 Entry schema

```lua
{
  name        = "kwikplanet.mp4",   -- base file name (or folder name for a sequence); never empty
  path        = "videos/myvideo",   -- folder under assets/, no leading/trailing "/"
  links       = { { page = "video", layers = { "rect_0" } } },
  sheetInfo   = "sprites/uma.lua",  -- sprites only, optional
}
```

- `name` is always non-empty. An entry keyed by an empty name is a bug (5.6), not a state to
  preserve.
- `path` is the **folder under `assets/`, including the kind folder**, and is never stripped of
  the book's `videoDir`. `videoDir` / `resolveVideoDir` / the `v:gsub("audios/","")` rewrites in
  `assetHelper` are removed; a single rule replaces them: *the entry's key is
  `path .. "/" .. name`, exactly the value a class file carries.*
- **A folder asset is a special case.** `video_png` is not one file but a numbered-image sequence,
  so its entry names the folder and carries no extension:

  ```lua
  { name = "my_png_seq", path = "videos/my_png_seq", links = {} }
  ```

  Its key is `path` (the folder), and its class value is `path` too. Every other kind is a file
  asset, keyed `path/name`.
- Extra fields are preserved on rewrite (forward compatibility).

### 2.4 Link schema

```lua
links = {
  { page = "video", layers = { "rect_0", "ellipse_0" } },
}
```

- at most one link per `page`;
- `layers` is the list of layers on that page that use the file, in insertion order;
- `layers` is omitted (or empty) for a page-level asset (audio/sync); the presence of the link
  records the page;
- a layer appears at most once per link, and at most one entry per section on a page may name a
  given layer (one asset per layer per class).

### 2.5 Canonical key and path rules

- key: `path .. "/" .. name` for a file asset, `/`-separated, relative to `assets/` (e.g.
  `videos/kwikplanet.mp4`, `audios/short/Thunder.wav`, `particles/air_stars.json`); `path` for a
  folder asset (`videos/my_png_seq`).
- A class value is that key for `video`, `particles`, `sprite` and `sync` (sync drops the leading
  `audios/`: `audios/sync/x.mp3` → `sync/x.mp3`) and for `video_png` (the folder). `web` drops the
  leading `www/` (`www/pages/app/index.html` → `pages/app/index.html`) and keeps subpaths (Q5).
  `audio` carries `name` and a separate `folder` (§3).
- Two entries whose keys are equal are the same asset; the loader merges them (union of links)
  rather than keeping duplicates.

### 2.6 Compatibility with files already on disk

Existing projects must load unchanged. The reader normalises:

| Legacy | Normalised to |
| --- | --- |
| `{page = "video", layers = {}}` (the historical formatting) | `{ page = "video", layers = {} }` |
| `audios = {}` / missing section | empty section, created on first write |
| `path = ""` or `path = "myvideo"` (videoDir-stripped) | re-derived from the file's real folder (`videos`, `videos/myvideo`) |
| `name = ""` | dropped (it names no file) |

No section is invented. A file the CLI wrote with a section the editor does not know is preserved
verbatim (2.3, 5.2).

## 3. Class → asset binding

The mapping from a chosen file to the class property, and back, is the single source of truth for
both the editor and `kwik asset`:

| Class | Class file | Property ← key | Section |
| --- | --- | --- | --- |
| `video` | `layer/<layer>_video.lua` | `properties.url` = `path/name` | `videos` |
| `video_png` | `<layer>_video_png.lua` | `properties.url` = `path` (a **folder**, no extension; the entry's `name` is the folder basename), plus `prefix`/`startIndex`/`numOfImages` (Q4) | `videos` |
| `particles` | `<layer>_particles.lua` | `properties.filename` = `path/name` | `particles` |
| `sprite` | `<layer>_sprite.lua` | `properties.filename` = `path/name`; `properties.sheetInfo` = the sibling `.lua` key | `sprites` |
| `web` | `<layer>_web.lua` | `properties.url` = the entry key with the leading `www/` dropped, subpaths kept (`pages/app/index.html`) (Q5) | `www` |
| `sync` | `<layer>_sync.lua` | `audioProps.filename` = `path/name` with `audios/` dropped; `textProps.sentenceDir` = the same minus extension | `syncs` |
| `audio` | `components/<page>/audios/<sub>/<name>.lua` | `properties.filename` = `name`; `properties.folder` = the subclass | `audios` |

Rules:

- **`video_png`'s property is `url`, not `folder`.** The runtime reads
  `UI.props.assetDir .. props.url .. "/" .. props.prefix` (`layer_video_png.lua:8`), so the
  canonical property is `properties.url` = the folder (`videos/my_png_seq`); the plugin's
  `replacement/defaults/video_png.lua` still carries a stale `folder = "test"` and a template
  that renders `url = "{{elURL}}"` — reconcile both to `url` as part of this work.
- **Read tolerantly, write one place.** The reader accepts `model.url` and `model.properties.url`
  (and `model.filename`/`model.properties.filename`) so old in-flight models still load; the writer
  always uses the table above. This fixes defect 2 at the root.
- `mergeAsset` (`controller/index.lua:496`) currently sets `properties.file`/`properties.folder`/
  `properties._name`, a third spelling that only the audio save path maps. Replace it with the
  binding table; keep a compatibility read of `file`/`_name`.
- Sprite records its `sheetInfo` sibling in the model (the disabled
  `xtest_save_spritesheet_*` says this was intended); `kwik asset` treats the texture as `name` and
  the `.lua` as `sheetInfo`.
- `audio` has no layer: its "link" is `{ page = "<page>" }` (no `layers`), and its `path` is
  `audios/<subclass>`. The entry shape is the one the disabled test documents:
  `{ name = "click.mp3", path = "audios/short", links = { { page = "page1" } } }`.

## 4. Reading (`asset.index.controller:read`)

`read(book[, _model][, UI]) -> assets, map`, unchanged in shape.

1. **Load the file fresh.** Do not `require` it: it is data, and `require` caches, so an edit made
   while the editor is open (by the user, the exporter, or `kwik asset`) is invisible. Use
   `loadfile` + `setfenv` (as `lib/classes.lua` does for plugin defaults) or clear
   `package.loaded["App.<book>.assets.model"]` first.
2. **Scan the folders** (§4.1) and merge by canonical key: the file's links win for files that
   exist; a file with no entry is appended with `links = {}`; an entry whose file is gone is
   dropped. Two entries with the same key are merged (union of links).
3. **Split audio** into `audios` (short/long) and `syncs` (`audios/sync`).
4. **Return** the result — there is no cache (§4.3).

### 4.1 Folder scan

- one list per top-level folder under `assets/`;
- skip dotfiles, `*.lua`, `*.json`, `*@2x*`, `*@4x*` — **except `particles/`, where the `.lua` /
  `.json` emitter is the asset and `@2x` is filtered too**;
- `readAssetParticles`' current filter is `a and b and file:find(".lua") or file:find(".json") and c`
  — an operator-precedence bug, and it does not filter `@2x`. Both must be fixed, and both must be
  shared with the CLI so `kwik asset list` and the editor list the same files.
- `www/` may hold subfolders; an entry's `path` keeps them (`www/pages/app`).

### 4.2 Failure handling

A `model.lua` that is missing, empty, or fails to load must **not** be overwritten.
`loadAssetModel`'s "create the default" path is removed:

- missing → behave as an empty model, write nothing until the first successful save (the default
  is then produced by the writer, §5);
- unparseable → return the empty model plus a diagnostic; **never write** over a file that has
  content. The editor reports it the way the CLI does (exit 3 / a visible error), because silently
  replacing it is how assets and links are lost.

### 4.3 Cache — removed

There is **no App Support cache** (Q6). The folders are small and the cache was wrong twice over:
keyed on folder mtimes only (a `model.lua` edit was invisible) and unable to see a same-second
save. Delete `loadCachedAssets`/`saveAssetCache`/`_mtimeCachePath`/`_assetsCachePath`/
`_snapshotFolderMtimes`/`_mtimesChanged` and re-scan on every `read`. Refreshing the scan is the
CLI's job (`kwik asset list`/`sync`, which re-scan every run); the editor re-scans on load.

## 5. Writing (`renderAssets`)

### 5.1 When it runs

Every save of a class whose binding table (§3) has an entry, plus every unlink/delete. Replace
`classWithAssets` with a lookup in the binding table, so `sync`, `web` and `video_png` are covered
and `www`/`thumbnail`/`font` stop being listed. Passing the *kind* (section) explicitly removes the
`class == nil` magic that defect 1 is built on.

When the write is disabled (§5.7) the class file and the in-memory table are still updated; only
the `model.lua` write is skipped.

### 5.2 Merge, do not regenerate

`renderAssets` must **merge** the requested change into the on-disk model and write it back:

- load the current file (§4);
- apply: ensure the entry for the key exists, set `path`, add/replace the `{page}` link, append the
  layer once (and remove that layer from every other entry of the section on that page);
- write all sections, including ones this save does not touch, and unknown fields, in the file's
  existing order (new entries appended);
- never empty a section.

The Mustache template and `UI.editor.assets`-as-the-only-source are retired. `UI.editor.assets`
remains the in-memory view for the asset table, refreshed from the merge result.

### 5.3 Serialisation

A small hand-written serialiser, not `lustache`:

- `local M = {` … `}` + `return M`, two-space indent, one entry per line for `name`/`path`/
  `sheetInfo`, and the link list as in §2.4;
- string values escaped for Lua (`\`, `"`, newline);
- keys and entries stable and diffable — a save that changes one link changes one line;
- UTF-8 file names preserved.

The CLI writes the same shape, so a file touched by either tool stays a one-line diff.

### 5.4 Atomicity and undo

Write through the existing temp-dir + `backupFiles` + `copyFiles` path (as other rendered files
do), so a failed write leaves the previous file intact and the undo template still works. A parse
failure means **write nothing** (§4.2).

### 5.5 Link maintenance

- one asset per layer per class per page: when a layer is re-pointed, remove it from the old entry
  in the same commit;
- `removeDuplicatedLayer` currently hardcodes `"videos"` and iterates while removing — make it take
  the section name and collect-then-remove;
- entry identity is the canonical key (§2.5): `findEntry` compares `path`/`name`, not `name` alone,
  so the same file name in two subfolders is two assets.

### 5.6 No placeholder entries

Never write an entry with an empty `name` (defect 2), and never write a link whose page is empty.
If the caller has no key and no page, that is a bug to report, not a row to save.

### 5.7 Disabled while the CLI owns the file (Q2)

When the CLI is the writer, the editor must stop writing `model.lua` — otherwise its next
asset-class save clobbers the CLI's links. Add one setting, read the way `httpServer` is
(`env.props` in `Solar2D/main.lua`, surfaced as an editor option so it can be toggled without a
hand edit):

```lua
env.props.assetModelWrite = false   -- default true; false = the editor never writes model.lua
```

- `renderAssets` still runs, still updates the class file and the in-memory table (so the asset
table shows live links), and **skips the `model.lua` write**; it reports `assets: read-only
(model.lua owned by the CLI)` once.
- `read` is unaffected: the editor shows what the CLI wrote.
- `kwik` sets/expects this in `main.lua` the same way `--editor` and the HTTP server are handled
  (SPEC §23 in kwik5-CLI); `kwik asset` may also refuse to run while a Simulator with
  `assetModelWrite ~= false` is serving, with a hint naming the flag.
- With the flag on (the default), the merge in §5.2 applies; a CLI run and an editor session are
  simply not concurrent. This replaces file locking.

## 6. The asset editor UI flow

### 6.1 Create / set — "choose a file, set it on a layer"

Unchanged conceptually; must go through §3 and §5:

1. user selects a layer (or, for audio, a page);
2. user picks a file in the asset table;
3. the tool's `mergeAsset` writes the class property from §3 and loads the class editor;
4. on save, `renderAssets` merges the entry + link (§5.2) and the class file is rendered as today.

### 6.2 Re-point

Selecting a different file for a class that already exists updates the property and moves the link
(§5.5). No confirmation is required (the editor's current behaviour); the change is reported in the
editor log and is undoable.

### 6.3 Unlink

A class keeps its other properties; only the asset property is cleared and the layer is removed
from the link. An entry with no links left stays (the file is still there); it becomes a prune
candidate for §7.

### 6.4 The trash icon is unlink-only (Q3)

The asset table already dispatches `isDelete = true` (`assetTableListener.lua:69`), and nothing
handles it: `selectTool.lua` ignores `params.isDelete`, and `controller/index.lua:626` is
`print("isDelete")`. Desired — **unlink, never delete the file**:

- clear the class property that references it (the class stays attached) and remove the layer from
  every link that names it, across pages;
- drop the entry when its last link goes (the file stays on disk);
- all-or-nothing across the affected class files and `model.lua`;
- record it in the undo backup.

Deleting the media file itself is out of scope for v1. If it is ever added, it is a separate,
confirm-first action — a file can be shared by several pages and books, and the CLI has no delete
verb either (Q3).

### 6.5 Import a file

"Open folder" (`commands.lua:1339 openFinder`) stays, and gains a real import: copy a file from
anywhere into the right folder (`videos/`, `audios/short`, …), then refresh the asset table. This
is the editor counterpart of `kwik asset link --copy`. Never overwrite an existing file without
confirmation.

### 6.6 Audio page components

Audio is not a layer. `link --class audio --type <short|long|sync>` writes
`components/<page>/audios/<type>/<name>.lua` plus `models/<page>/audios/<type>/<name>.json`, appends
the name to the scene's `components.audios.<type>`, and records `{ page }` in `audios`/`syncs`.
`sync` audio has both a page-component form and a `sync` **layer** class (`audioProps.filename` +
`textProps.sentenceDir`); §3 covers the latter, §6.6 the former.

## 7. Check and reconcile

The editor should own the same two operations the CLI exposes as `kwik asset check` and
`kwik asset sync` (SPEC §23), so an editor-only project can be inspected and repaired without the
CLI.

### 7.1 Check (read-only)

Validate `model.lua` against the filesystem and the code, and report without writing (Q3):

| finding | meaning |
| `broken` | an entry's file/folder is not under `assets/` |
| `dangling` | a link names a page or layer that no longer exists |
| `unlinked` | a class file names a key that has no entry |
| `stale` | an entry/link nothing references |
| `duplicate` | two entries with the same key, or a layer in two entries of one section on a page |
| `bad-entry` | empty `name`, empty page, `@2x`/`@4x` as the only file, a `video_png` entry that is not a folder |

Report per book, and surface a count in the editor's log; the CLI's `check` is the headless form
and exits non-zero when anything is found.

### 7.2 Sync (the repair)

- read every page's scene and every layer's class file, extract the key each class uses (§3);
- compare with `model.lua`:
  - `missing` — referenced but absent → add the entry + link;
  - `broken` — entry's file not under `assets/` → report; drop only on request;
  - `stale` — entry/link nothing references → report; drop only on request (`--prune` in the CLI);
- merge, never regenerate (§5.2); write nothing when the model cannot be parsed.

This is the disabled `xtest_edit_index_manually` requirement, and it is what makes `model.lua`
trustworthy after a hand edit, an export or a CLI run.

## 8. Migration

- **No flag, no version marker.** On the first successful `renderAssets` the file is written in the
  canonical shape; until then the old file is read as-is (§2.6). A normalisation pass is not run on
  load, so a book with no asset edits is not touched.
- Legacy `path` values are re-derived from the file system during the read, so a videoDir-stripped
  path is corrected on the next save rather than migrated in place.
- Books that already conform (e.g. `replacement`'s `videos`) are byte-identical after a no-op save.
- The CLI's `kwik asset show`/`sync` (SPEC §23) accept both the old and the new file; the CLI never
  requires the editor to have run.

## 9. Tests

`Solar2D/Test/asset/suite_assets.lua` is the natural home, and is entirely disabled:

- rename every `xtest_*` to `test_*` so lunatest runs it (`test/lunatest.lua:565` matches names
  starting with `test`), or delete the cases that were only notes;
- remove the hardcoded `_TMP = "<PATH_TO_HOME>/Documents/GitHub/kwik-visual-code/…"` and use a temp
  fixture under the simulator's temporary directory;
- add cases for: a merge that preserves a section the editor does not know; two assets with the
  same `name` in different folders; re-pointing a layer (old link removed); a sprite with
  `sheetInfo`; a `sync` class; a `web` class with a subpath (`pages/app/index.html`); a
  `video_png` folder entry; a `check` run over a deliberately broken file (broken/dangling/
  unlinked/stale/duplicate/bad-entry); a missing / unparseable `model.lua` (no overwrite);
  `sync` adding a missing entry, reporting a stale one and `--prune` dropping it; and the new
  sections (`images`/`fonts`/`thumbnails`) surviving a save untouched;
- keep the CLI's `test/internal/asset/` (SPEC §23.9) as the other half of the same fixtures, so a
  file either tool writes is readable by the other.

## 10. Resolved

All six questions were answered by the owner on 2026-09-30; the answers are folded into the
sections named below.

| # | Answer | Where |
| 1 | `images`/`fonts`/`thumbnails` are **populated by the CLI**; the editor gets each section's behaviour later | §2.2, §2.3 |
| 2 | **Disable the editor's `model.lua` write** while the CLI owns it (`env.props.assetModelWrite = false`) | §5.7 |
| 3 | **Unlink only** — the file is never deleted; both sides get a read-only **check** for broken links / inconsistency | §6.4, §7.1 |
| 4 | `video_png` is a folder asset recorded under `videos`: `{ name = "my_png_seq", path = "videos/my_png_seq" }`, `properties.url` = the folder | §2.3, §3 |
| 5 | `web.url` may carry a subpath (`pages/app/index.html`); the binding drops the `www/` prefix | §2.5, §3 |
| 6 | Drop the App Support cache; the CLI re-scans and writes via its own command, the editor re-scans on load | §4.3 |
