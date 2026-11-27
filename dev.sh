#!/usr/bin/env bash
# Dev loop: the plugin on top of a normal Neovim config.
#
#   ./dev.sh                      # open nvim with geovim on the runtimepath
#   ./dev.sh lua/geovim/data/lines.geojson
#
# Why not just `nvim --cmd 'set rtp^=...'`: with a plugin manager in play
# (lazy.nvim rebuilds the runtimepath at startup) the --cmd form is erased
# before anything can use it, and adding the path later does not source
# plugin/*.lua either. Hence: set the path, then :runtime the plugin file.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

exec nvim \
  -c "set rtp^=${here}" \
  -c "runtime plugin/geovim.lua" \
  -c "lua require('geovim').setup({})" \
  "$@"
