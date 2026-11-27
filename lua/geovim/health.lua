-- :checkhealth geovim
--
-- A plugin cannot install treesitter parsers on a user's behalf, so the honest
-- thing is to report exactly which ones are missing and let them run :TSInstall.
local M = {}

-- grammar -> the formats that ride it
local NEEDED = {
  { lang = "json", covers = "geojson, topojson" },
  { lang = "xml", covers = "kml, kmz, gpx" },
  { lang = "csv", covers = "csv" },
}

local function has_parser(lang)
  return #vim.api.nvim_get_runtime_file("parser/" .. lang .. ".so", false) > 0
end

function M.check()
  local health = vim.health or require("health")
  health.start("geovim")

  -- ripgrep: the picker's only hard dependency
  if vim.fn.executable("rg") == 1 then
    health.ok("ripgrep: " .. vim.fn.exepath("rg"))
  else
    health.error("ripgrep (rg) not found - :GeoFiles shells out to it", {
      "install ripgrep, e.g. `sudo apt install ripgrep` or `pacman -S ripgrep`",
    })
  end

  -- telescope
  if pcall(require, "telescope") then
    health.ok("telescope.nvim found")
  else
    health.error("telescope.nvim not found - the picker is the only thing GeoVim uses it for", {
      "install nvim-telescope/telescope.nvim",
      "the filetype maps in geovim.filetypes work without it",
    })
  end

  -- filetype detection, measured rather than assumed
  local ft_problems = {}
  for ext, ft in pairs(require("geovim.filetypes").extension) do
    local got = vim.filetype.match({ filename = "probe." .. ext })
    if got ~= ft then
      table.insert(ft_problems, string.format("%s -> %s (expected %s)", ext, tostring(got), ft))
    end
  end
  if #ft_problems == 0 then
    health.ok("filetype map applied (kml/kmz/gpx -> xml, topojson -> json)")
  else
    health.error("filetype map incomplete", ft_problems)
  end

  -- treesitter parsers
  local missing = {}
  for _, entry in ipairs(NEEDED) do
    if has_parser(entry.lang) then
      health.ok(string.format("parser %-5s %s", entry.lang, entry.covers))
    else
      table.insert(missing, entry.lang)
    end
  end
  if #missing > 0 then
    health.warn("missing treesitter parsers: " .. table.concat(missing, " "), {
      ":TSInstall " .. table.concat(missing, " "),
      "without them these files fall back to Vim regex syntax highlighting",
    })
  end
end

return M
