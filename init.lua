-- Developer harness. Load the plugin straight out of this directory:
--
--     nvim -u ~/dev/geovim/init.lua
--
-- This is not part of the plugin (a real install uses plugin/geovim.lua via
-- runtimepath). It exists so the repo can be tried without editing anybody's
-- config.
local here = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h")
vim.opt.runtimepath:prepend(here)

require("geovim").setup({})
