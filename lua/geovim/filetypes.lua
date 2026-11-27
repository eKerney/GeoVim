-- Filetype mapping for geodata.
--
-- Everything here rides an existing treesitter grammar; GeoVim refuses to ship
-- a custom grammar. GeoJSON is JSON, KML/GPX/KMZ are XML, CSV has its own
-- grammar upstream -- so "highlighting support" is a filetype map plus an
-- :TSInstall, not code.
--
-- Why an explicit map instead of trusting the runtime:
--   * .geojson -> json and .csv -> csv ARE in $VIMRUNTIME/lua/vim/filetype.lua.
--   * .kml, .kmz, .gpx and .topojson are NOT. A .kml only lands as xml when the
--     file happens to start with an <?xml declaration, because Nvim sniffs
--     content -- strip that line and the buffer has no filetype at all.
local M = {}

M.extension = {
  kml = "xml",
  kmz = "xml",
  gpx = "xml",
  topojson = "json",
}

--- Idempotent: vim.filetype.add uses last-match-wins, so re-registering is free.
function M.setup()
  vim.filetype.add({ extension = M.extension })
end

return M
