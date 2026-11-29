-- GeoVim — geodata files in Neovim.
--
-- The user-facing surface lives in plugin/geovim.lua (commands) and here
-- (configuration). Nothing in this module touches a users' keymaps until
-- setup() is called, so loading the plugin is inert.
local M = {}

M.defaults = {
  -- extensions matched by the picker and mapped to a filetype
  extensions = { "geojson", "topojson", "kml", "kmz", "gpx", "csv" },

  -- set to false to install no keymaps at all
  keymaps = {
    files = "<leader>gv",
  },

  -- Metadata preview in the picker (features, bbox, CRS, fields).
  -- python: explicit interpreter; nil = first of python3/python on PATH.
  -- Point it at a venv with pyogrio installed for exact counts and real CRS on
  -- KML/GPX/GPKG; otherwise a stdlib fallback handles GeoJSON/CSV/KML.
  preview = {
    enabled = true,
    python = nil,
    timeout_ms = 5000,
  },
}

M.config = vim.deepcopy(M.defaults)

--- Create the user commands. Called from plugin/geovim.lua at startup and from
--- setup(), so the command exists either way — including in a dev checkout
--- where the runtimepath is added after startup and plugin/ never gets sourced.
--- @return boolean created
function M.commands()
  if vim.fn.exists(":GeoFiles") == 2 then
    return false
  end
  vim.api.nvim_create_user_command("GeoFiles", function()
    require("geovim.picker").files()
  end, { desc = "GeoVim: find a geodata file in the project" })
  return true
end

--- Apply user options. Safe to call more than once.
--- @param opts table|nil
function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})

  require("geovim.filetypes").setup()
  M.commands()

  if M.config.keymaps and M.config.keymaps.files then
    vim.keymap.set("n", M.config.keymaps.files, function()
      require("geovim.picker").files()
    end, { desc = "GeoVim: find geodata file" })
  end

  return M
end

--- Open the geodata picker. Same thing :GeoFiles does.
--- @param opts table|nil telescope picker overrides
function M.files(opts)
  require("geovim.picker").files(opts)
end

return M
