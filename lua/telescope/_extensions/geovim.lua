-- Telescope extension registration, so `:Telescope geovim` works after
-- require("telescope").load_extension("geovim").
local picker = require("geovim.picker")

return require("telescope").register_extension({
  exports = {
    files = function(opts)
      picker.files(opts)
    end,
  },
})
