# Contributing to the Solar2D runtime plugin

## Set up

```bash
git clone https://github.com/Kwik-Dev/kwik5-plugin && cd kwik5-plugin
git clone https://github.com/Kwik-Dev/kwik5-plugin_build   # the packer
./kwik5-plugin_build/build.sh --no-upload
```

There is no build in this repository — it is Lua and assets, packed by `kwik5-plugin_build`. To try a
change, build the tarball and install it into a scratch project with `kwik install --plugin`.

## Where things live

| path | what |
| --- | --- |
| `kwik/` | the runtime: editor, commands, components, server |
| `resources/` | assets the plugin ships |
| `kwik/extlib/` | vendored Lua libraries — keep their headers and licences |
| `version.txt` | the stamp and the `requires.cli` floor |

## Rules that bite

* **Lua 5.1, Solar2D's dialect.** No `goto`, no bitwise operators; `string.format`, not `%` on tables.
* **A vendored file is edited only with its header intact**, and the README's credit list updated in
  the same PR.
* **The Simulator is the test.** There is no CI for behaviour; the PR says what was run, and by hand.
