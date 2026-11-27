-- Auto-loaded on startup. Keep this file small: commands and filetypes only.
if vim.g.loaded_geovim == 1 then
  return
end
vim.g.loaded_geovim = 1

require("geovim.filetypes").setup()
require("geovim").commands()
