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
