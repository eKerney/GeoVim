-- Telescope previewer that shows geodata metadata instead of the raw file.
--
-- Why not the default file previewer: a GeoJSON in a preview pane is a wall of
-- coordinates. What you actually want to know while browsing is how many
-- features, what geometry, where on earth, which CRS, and what the attributes
-- are called. scripts/info.py computes that; this renders it.
--
-- Runs asynchronously and caches per (path, mtime): the previewer re-fires on
-- every cursor move, and a synchronous python spawn per keystroke makes the
-- picker feel broken. A 44KB file resolves in ~40ms; a 30MB one no longer
-- blocks the UI at all.
local M = {}

local cache = {}   -- [path .. mtime] = lines

--- Plugin root, so scripts/info.py resolves in a dev checkout, a pack/*/start
--- install, or a plugin manager's own directory. `debug.getinfo` on this file
--- gives .../lua/geovim/preview.lua -> two levels up.
local function root()
  local src = debug.getinfo(1, "S").source:sub(2)
  return vim.fn.fnamemodify(src, ":h:h:h")
end

local function python()
  local cfg = require("geovim").config
  local p = cfg.preview and cfg.preview.python
  if p and p ~= "" then
    return p
  end
  for _, cand in ipairs({ "python3", "python" }) do
    if vim.fn.executable(cand) == 1 then
      return cand
    end
  end
  return nil
end

local function human(n)
  if not n then return "?" end
  local units = { "B", "KB", "MB", "GB" }
  local i = 1
  while n >= 1024 and i < #units do
    n = n / 1024
    i = i + 1
  end
  return string.format(i == 1 and "%d%s" or "%.1f%s", n, units[i])
end

local function bbox_lines(bbox)
  if type(bbox) ~= "table" or #bbox < 4 then return {} end
  return {
    string.format("  bbox        %.5f, %.5f", bbox[1], bbox[2]),
    string.format("              %.5f, %.5f", bbox[3], bbox[4]),
  }
end

--- Turn the info.py JSON into display lines. Kept dumb so the python side can
--- grow without the Lua changing.
local function render(path, data)
  local out = {
    " GeoData",
    " ─────────────────────────────────────────",
    " " .. vim.fn.fnamemodify(path, ":t"),
    string.format(" %s   %s   (%s)", human(data.bytes), data.format or "?",
                  data.engine or "?"),
    "",
  }
  if data.rows then
    table.insert(out, string.format("  %-11s %s", "features", data.rows))
  end
  if type(data.geometry) == "table" and #data.geometry > 0 then
    table.insert(out, string.format("  %-11s %s", "geometry", table.concat(data.geometry, ", ")))
  end
  if data.crs then
    table.insert(out, string.format("  %-11s %s", "crs", data.crs))
  end
  for _, line in ipairs(bbox_lines(data.bbox)) do
    table.insert(out, line)
  end
  if type(data.fields) == "table" and #data.fields > 0 then
    table.insert(out, "")
    table.insert(out, string.format("  fields (%d)", #data.fields))
    local row = "   "
    for i, f in ipairs(data.fields) do
      local f2 = f .. (i < #data.fields and ", " or "")
      if #row + #f2 > 46 then
        table.insert(out, row)
        row = "   "
      end
      row = row .. f2
    end
    if row ~= "   " then table.insert(out, row) end
  end
  if type(data.notes) == "table" and #data.notes > 0 then
    table.insert(out, "")
    for _, n in ipairs(data.notes) do
      table.insert(out, "  note: " .. n)
    end
  end
  return out
end

--- @param opts table|nil telescope picker opts
--- @return table|nil previewer, or nil to let the caller use the default
function M.new(opts)
  local cfg = require("geovim").config
  if cfg.preview and cfg.preview.enabled == false then
    return nil
  end
  local py = python()
  if not py then
    return nil
  end
  local script = root() .. "/scripts/info.py"
  if vim.fn.filereadable(script) == 0 then
    return nil
  end

  local ok_pv, previewers = pcall(require, "telescope.previewers")
  if not ok_pv then
    return nil                     -- no telescope: caller falls back
  end
  local timeout = (cfg.preview and cfg.preview.timeout_ms) or 5000

  return previewers.new_buffer_previewer({
    title = "GeoData",
    define_preview = function(self, entry, _status)
      local path = entry.path or entry.value
      local buf = self.state.bufnr
      if not path or buf == nil then return end

      -- Async stat, then async render. If the stat never fires the pane stays on
      -- the placeholder — honest silence rather than a wrong number.
      (vim.uv or vim.loop).fs_stat(path, function(_, st)
        if not st then return end
        local key = path .. ":" .. tostring(st.mtime.sec) .. ":" .. tostring(st.size)
        vim.schedule(function()
          if not vim.api.nvim_buf_is_valid(buf) then return end
          if cache[key] then
            vim.api.nvim_buf_set_lines(buf, 0, -1, false, cache[key])
            return
          end
          vim.api.nvim_buf_set_lines(buf, 0, -1, false, { " reading " .. vim.fn.fnamemodify(path, ":t") .. " …" })
          vim.system({ py, script, path }, { text = true, timeout = timeout },
            function(res)
              local lines
              if res.code ~= 0 or not res.stdout or res.stdout == "" then
                lines = { " GeoData", "", "  preview failed",
                          "  " .. ((res.stderr or ""):gsub("\n.*", "")) }
              else
                local ok, data = pcall(vim.json.decode, res.stdout)
                lines = ok and render(path, data)
                    or { " GeoData", "", "  could not parse info.py output" }
              end
              cache[key] = lines
              vim.schedule(function()
                if vim.api.nvim_buf_is_valid(buf) then
                  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
                end
              end)
            end)
        end)
      end)
    end,
    teardown = function() end,
  })
end

return M
