# kwik5-plugin

The Solar2D runtime that ships with **Kwik 5**: the editor, the exported book runtime, the
installer and the Simulator skins, packed into `kwik5-plugin.tgz` and installed by `kwik install`.

```bash
./build.sh --no-upload        # → kwik5-plugin.tgz (version stamped from the tag)
```

`build.sh` is driven by `kwik5-plugin_build` and pinned by the CLI's release channels; the plugin
declares `requires.cli` in `version.txt` so an old `kwik` cannot install a plugin it cannot run.

## Licence

MIT — see [`LICENSE`](LICENSE). Everything the customer runs is free and open source (D2); the paid
product is Kwik Cloud, the GPU compute behind it.

Vendored libraries keep their own headers and licence files: `kwik/extlib/` (metalua,
nanostores, transition2lib, robotlegs, lustache, lunatest, materialui), `kwik/assets/mui/`
(Material icons, Apache-2.0) and the Coronalabs/ Solar2D installer skins.

## Documentation

The manual is [`Kwik-Dev/kwik5-document`](https://github.com/Kwik-Dev/kwik5-document): the editor,
the page model, the runtime. `kwik/editor/asset/SPEC.md` and `kwik/server/SPEC_*.md` are the internal
contracts for the parts that have one.

## Build and test

This repository is the **source**; the release artifact `kwik5-plugin.tgz` is built by
[`Kwik-Dev/kwik5-plugin_build`](https://github.com/Kwik-Dev/kwik5-plugin_build) (`build.sh`, which
packs `kwik.lua`, `metadata.lua`, `kwik/` and `resources/`).

```bash
./build.sh --no-upload        # in a kwik5-plugin_build checkout beside this one
kwik install --plugin <the .tgz>   # into a project, to try it
kwik run                           # launch the Simulator
```

`version.txt` is stamped by the release; `requires.cli` in it is a floor the CLI enforces before it
installs.

## Contributing

See [`CONTRIBUTING.md`](CONTRIBUTING.md) and [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md).
Questions about *using* Kwik belong in the manual: https://github.com/Kwik-Dev/kwik5-document. A vulnerability goes
to [`SECURITY.md`](SECURITY.md), never to a public issue.

## Licence

MIT — see [`LICENSE`](LICENSE). Everything the customer runs is free and open source (D2). The paid
product is **Kwik Cloud**: GPU time and the credit ledger, the one part a laptop cannot fake (D3).
