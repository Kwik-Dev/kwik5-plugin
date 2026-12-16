# HANDOFF — gating paid books (plugin issue #61)

Status: **implemented and released in `20261215-0517`.** §2–§4 are done in
`kwik/components/bookstore/` — one helper composes `book.url or model.URL`, one merges
`book.headers` with `book.auth(book)`, a `403` is retried exactly once after `auth()` runs again and a
`401` is not retried at all — and the manual's Bookstore section documents the fields.

Observed, not just argued: in the Simulator against a deployed gated origin (a Cloudflare Worker over
a private R2 bucket) a public and a gated book downloaded in one pass, the `Authorization` header
arrived on the manifest, the thumbnail and a paid page zip, an expired token produced exactly one
retry and a missing header produced `401` with no retry. `kwik install --tag 20261215-0517` installs
it here; the samples' `docs/BOOKSTORE.md` records the symlinked-dev-loop caveat.

Otherwise this file is the context a new session needs to work on
[Kwik-Dev/kwik5-plugin#61](https://github.com/Kwik-Dev/kwik5-plugin/issues/61) — per-book `url` /
`headers` / `auth` for the bookstore's asset fetches — without re-deriving what the previous session
learned the hard way. Read the issue first: it is the contract. This file is the map.

---

## 1. Where the code is, and what ships

| path | state |
| --- | --- |
| `kwik/components/bookstore/**` | **Lua sources, plain text.** This is what you edit. |
| a project's `Solar2D/lua_modules/kwiksher/` | **Lua 5.1 bytecode**, installed by `kwik install`, gitignored — never edit it, it is regenerated |
| `.github/workflows/release.yaml` | the only producer of `kwik5-plugin.tgz`: exports the working tree with `git archive`, compiles it with the pinned `kwik5-plugin_build` toolchain, publishes the asset. So: **edit sources here, tag, release, then `kwik install --tag <tag>` in a project** |
| `.kwik/project.json` (in a project) | pins the tag *and* the digest; bumping the plugin means re-installing there and committing that file |

Nothing in this repository needs a build step to be exercised: the Simulator runs the project's
installed copy, so the loop is *edit plugin source → build a local tarball or use a dev tag →
`kwik install` → `kwik run` in a sample*.

Adjacent repos, for the sample side (all unmerged as of this handoff):

| repo | ref | what it carries |
| --- | --- | --- |
| `Kwik-Dev/kwik5-CLI` | `feat/pack-assets` (PR #53) | `kwik script run pack_assets` / `kwik bookserver pack` — writes `bookshop/<book>/{assets.json,<assetDir>/<page>.zip,bg.png}` |
| `Kwik-Dev/kwik5-CLI` | `test/editor-endpoint-hermetic` (PR #54) | the editor spec suite picks its own port (see §6) |
| `Kwik-Dev/kwik5-sample-bookstore` | `gui-labels` (PR #1) | the single-language sample: filter, scroll, cut scene, labelled figures |
| `Kwik-Dev/kwik5-sample-bookstore-i18n` | `main` + PR #2 | the versioned sample |
| `Kwik-Dev/kwik5-document` | `docs/bookstore-figures` (PR #31), `docs/bookstore-i18n-guide` (PR #32) | the manual's Bookstore section |

---

## 2. What the store does today (verified, not inferred)

`components/bookstore/controller/downloadManager.lua`:

- **`init()`** fetches `<model.URL><book.name>/assets.json` for every book in `model.books` — one
  `network.request`, **no headers**; a failure only logs `error in fetchAssets` and the book stays
  "not current".
- the fetched manifest is cached in the sandbox's `tmp/<book>.json`; `saveDownloadablesAsJson()`
  writes `tmp/downloadable_<book>.json`; `getDownloadables()` reads it back.
- **`processDownload` / `downloadAsset`** pull `<page>.zip` with `plugin.zip` and move the extracted
  `<page>/` into `Application Support/<book>/<assetDir>/`.
- **`hasDownloaded(book, version)`** = `Application Support/<book>/copyright.txt` exists.
- **`isUpdateAvailable(book, version)`** compares the *server* manifest against
  `Application Support/<book>_assets.json` entry by entry — `date` **and** `size`.

State machine (`smc/`): a download must go `smc:clickImage(book)` → `smc:startDownload(book, version)`
→ `smc:backThumbnail()`; `downloadManager.startDownload()` is never called directly because
`onDownloadComplete` → `onSuccess` exists only on `NetworkMap.Downloading`.

`view/` and `controller/` are bytecode in a project but sources here — the whole point of this repo.

---

## 3. The change #61 asks for, and where it lands

```lua
model.books.bookOne = {
  url     = "https://media.example.com/bookshop/",   -- overrides model.URL for this book
  headers = { Authorization = "Bearer …" },          -- static
  auth    = function(book) return { … } end,         -- per fetch, so a token can expire
}
```

Three landing points:

1. **model defaults / merge** — `model/base.lua` (and the example config `components/bookstore/index.lua`)
   so the fields exist and are documented; nothing else in the store should branch on them existing.
2. **URL composition** — every place that builds `<model.URL><book>/…` must go through one helper,
   e.g. `base(book) -> book.url or model.URL`, used for `assets.json`, each `<page>.zip` **and** the
   online thumbnail `bg.png` (`setButtonImage` in `view/thumbnailUtil.lua` fetches it).
3. **request composition** — the request table handed to `network.request` must merge
   `book.headers` and/or `book.auth(book)` (auth wins if both), for the manifest and the archives.

Failure policy (also in the issue): `403` → retry **once** after calling `auth` again, then fail the
book with a message the dialog can show; `401` → no retry. A book that fails to authorise is
*unreachable*, not *not purchased* — do not let it fall through to the buy flow.

`lib.queue` / `downloadAll` (project-side today, `App/bookstoreStatus.lua` in the samples) iterates
books through the state machine, so a mixed set (public + gated) must keep working — test that.

---

## 4. Two adjacent bugs worth fixing in the same release

Both were found while verifying the samples; both are in this repository's sources, both are small,
and #61's feature is hard to verify without the first one.

- **the installed record has no `size`.** A download started through the state machine leaves
  `Application Support/<book>_assets.json` with `date` but **not** `size`, so `isUpdateAvailable`
  reports `update` for ever and `pending()` (books not downloaded) never revisits it. The samples
  work around it in project code (`bookstoreStatus.reconcile`, which copies the missing sizes from
  `tmp/<book>.json` **without** touching `date` — copying the date erases a real update signal).
  Fix it where the record is written and the workaround can go.
- **`NetworkMap.Downloading:Entry` calls `ctxt:startDownload()` with no book**, so every download logs
  `Error smc:startDownload id is null` plus a traceback. The download it meant to start has already
  started; it is noise, but it is also the reason that state is hard to reason about.

---

## 5. How to exercise it

The bookstore needs a bookshop to fetch. Two ways, both without the project owning a packer:

```bash
# 1. pack with the CLI (PR #53; today: build kwik from that branch)
cd ~/GitHub/kwik5-sample-bookstore
kwik bookserver pack bookFree bookOne            # → BookServer/bookshop/<book>/…
python3 -m http.server 8080 --directory BookServer

# 2. or hand-write a stub: an assets.json plus one zip is enough to prove headers arrive
python3 -m http.server 8080 --directory /tmp/stub-bookshop
```

To *see* the headers, put a five-line logging stub in front (Python `http.server` subclass, or
`npx http-server` with a proxy); the store logs the URL it fetches (`http://…/assets.json`), which is
how every finding in §2 was made. `kwik run` + `kwik interact send <layer>` drives the UI; the
store's own state is `require("components.bookstore.smc.bookstoreFSM").getInstance().smc:getState().name`,
and the state lives on `fsm.smc`, not on the instance.

Sample project for the loop: `~/GitHub/kwik5-sample-bookstore` (one language) and
`~/GitHub/kwik5-sample-bookstore-i18n` (four book apps, `en`/`jp`). Both have a `BookServer/bookshop/`
already packed, and both set `model.URL` in `Solar2D/App/bookstore.lua` — that is the one line a
gated deployment changes.

---

## 6. Traps that cost the previous session real time

- **Nothing may assume port 9090 is free.** That port is the Simulator's HTTP server whenever a
  project runs with `env.props.httpServer = true`. The CLI's editor spec suite assumed it, and
  turned "cannot reach" (exit 4) into the endpoint's rejection (exit 3) — PR #54 makes the suite pick
  its own refused port. Any test you write that talks to a local server should do the same.
- **`system.ApplicationSupportDirectory` is a path *object* in Solar2D 3.0** — `tostring()` it before
  concatenating. And the sandbox's `tmp/` is **not** `system.TemporaryDirectory` (that is the OS temp
  dir); the store's `tmp/` is `<ApplicationSupportDirectory>/../tmp`.
- **`objs` nil on the interaction endpoint** (issue #60) — unrelated to this work, filed separately.
- The samples' editor window is the 960×640 skin (`kwik script run --script Scripts/editor_skin.py
  editor_skin`); the stock Kwik skins are mislabelled and crop a 480×320 page.
- `kwik screenshot` is not 1:1; capture the window (`screencapture -o -l<windowid>`) instead.

---

## 7. Release checklist for this change

1. Sources edited here; `kwik run` in a sample with the installed copy **does not** see them — that is
   expected. Build a local tarball with `kwik5-plugin_build/build.sh` (the workflow's pinned toolchain)
   or push a dev tag.
2. Bump `version.txt`'s `requires.cli` only if the change needs a newer CLI; the release workflow
   overwrites `version`.
3. Tag → `.github/workflows/release.yaml` publishes `kwik5-plugin.tgz`.
4. In each sample: `kwik install --tag <tag>`, commit the updated `.kwik/project.json` (digest + tag).
5. Update the manual's Bookstore section (`kwik5-document/content/advanced/bookstore/`) next to
   `model.URL`, and the samples' `docs/BOOKSTORE.md` if a workaround is retired.

---

## 7b. Model C: the transaction (done)

`IAP.lua` now forwards iap_badger's transaction on `command:purchaseCompleted` (and as
`IAP.lastTransaction`), for purchases and restores alike — A1 in
`kwik5-document/content/advanced/bookstore/paid_iap.md`. Nothing changes when nothing listens;
`kwik/test/bookstore_iap_test.lua` pins that down (`lua kwik/test/bookstore_iap_test.lua`), and
`kwik/components/bookstore/PAID_BOOKS.md` is the plugin-side note. The entitlement service the
manual describes does not ship with the plugin; the sample's `cloudflare/entitlement/` is the
reference.

## 8. Scope guards

- **Do not add a packer** to this repository or to a project. `kwik bookserver pack` (CLI #53) owns
  that; D19 is "one copy, never two".
- **Do not invent DRM, entitlement storage or receipt validation.** `auth` is a hook; the project —
  or the Journey Store's `POST /v1/entitlement/…` route in `kwik-dev-journey`, which already keeps its
  R2 bucket unaddressable and serves media only with `?t=<token>` — owns what it returns.
- **Do not break the unversioned, ungated case**: `model.URL` alone must keep working exactly as the
  samples do today.
