# GeoVim

Geodata files, handled properly in Neovim. The prior art is the `geodataviewer`
extension for VS Code: find a `.geojson` / `.kml` / `.csv` in the project, open
it, look at it on a map.

**Status: step 1 done, step 2 done, step 3 designed not built.**

| Step | What | State |
|---|---|---|
| 1 | Syntax highlighting for geodata filetypes | done — filetype map + treesitter |
| 2 | Telescope picker for every geodata file in the project | done — `:GeoFiles` |
| 3 | Map preview | not built; architecture decided, see below |

Non-goals: editing geometry, an attribute table, layer styling, reprojection UI.
This is a viewer.

## Requirements

- Neovim 0.9+ (developed on 0.12.6)
- `ripgrep` — the picker's only hard dependency
- `telescope.nvim` — for the picker; the filetype maps work without it
- treesitter parsers `json`, `xml`, `csv` — run `:TSInstall json xml csv` once,
  or check `:checkhealth geovim` for what is missing

## Install

lazy.nvim:

```lua
{
  "eKerney/GeoVim",
  dependencies = { "nvim-telescope/telescope.nvim" },
  opts = {},
}
```

Nothing is configured until `setup()` is called, and `setup()` only installs the
keymap. Filetype maps and the `:GeoFiles` command come from `plugin/geovim.lua`,
so they work even if you never call `setup`.

Try it without touching your config:

```sh
./dev.sh                                  # your normal config + this plugin
./dev.sh lua/geovim/data/lines.geojson    # ...and open a file
nvim -u ./init.lua                        # bare Neovim, no plugin manager
```

Two traps in the dev loop, both already handled by `dev.sh`:

- `nvim --cmd 'set rtp^=...'` does **not** work with lazy.nvim — the plugin
  manager rebuilds the runtimepath at startup and erases it.
- adding the runtimepath *after* startup does not source `plugin/*.lua` either,
  so `:GeoFiles` would be missing. Hence `:runtime plugin/geovim.lua`. `setup()`
  also registers the command, so either path ends with the command present.

## Commands

- `:GeoFiles` — pick a geodata file in the project (`<leader>gv` after `setup()`)
- `:Telescope geovim files` — the same picker, via Telescope's extension loader
- `:checkhealth geovim` — dependency and parser report

## Why no map *inside* the terminal

Terminal graphics protocols (kitty graphics, sixel) blit a bitmap into a cell
grid. There is no event layer: no pan, no zoom, no hover, no click-through to a
feature. `image.nvim` gives you a picture of a map; a GIS viewer whose whole
value is interaction would be a raster in a text editor.

The design instead: `:GeoPreview` renders the current buffer to GeoJSON
(`ogr2ogr` for KML/GPX/KMZ), serves it from a small local server, opens a browser
tab once, and pushes later saves to the open tab so it refreshes itself. Same
architecture as `markdown-preview.nvim` — offline, no egress, and the keystroke
stays in Neovim.

## Layout

```
plugin/geovim.lua              commands + filetype map (auto-loaded)
lua/geovim/init.lua            setup(), config, keymaps
lua/geovim/filetypes.lua       kml|kmz|gpx -> xml, topojson -> json
lua/geovim/picker.lua          Telescope picker over `rg --files`
lua/geovim/health.lua          :checkhealth geovim
lua/telescope/_extensions/     Telescope extension registration
init.lua                       dev harness, not part of the plugin
dev.sh                         dev loop: plugin on top of your own config
archive/working/               scratch experiments, outside the runtimepath
archive/legacy/                the first picker attempt, kept for reference
```

## License

MIT
