-- The Telescope picker. See docs/telescope.md for the API this leans on.
local M = {}

local function config()
  return require("geovim").config
end

--- argv for the file search.
--
-- Deliberately `rg --files` and not Telescope's default `find_files`, which
-- shells out to `fd`/`fdfind`. rg is already present wherever the user has
-- Telescope installed; fd usually is not, and a geodata picker should not
-- inherit that hidden dependency.
--
-- One --glob per extension rather than a `*.{a,b}` brace glob: no shell is
-- involved, so there is nothing to gain and one less quoting question.
--- @param extensions string[]
--- @return string[]
function M.find_command(extensions)
  local cmd = { "rg", "--files", "--color=never" }
  for _, ext in ipairs(extensions or config().extensions) do
    vim.list_extend(cmd, { "--glob", "*." .. ext })
  end
  return cmd
end

--- Open the geodata picker.
--- @param opts table|nil
function M.files(opts)
  opts = vim.tbl_extend("force", { cwd = vim.uv.cwd() }, opts or {})

  local ok, pickers = pcall(require, "telescope.pickers")
  if not ok then
    vim.notify("geovim: telescope.nvim is required for :GeoFiles", vim.log.levels.ERROR)
    return
  end
  local conf = require("telescope.config").values
  local finders = require("telescope.finders")
  local make_entry = require("telescope.make_entry")

  if vim.fn.executable("rg") == 0 then
    vim.notify("geovim: ripgrep (rg) not found; see :checkhealth geovim", vim.log.levels.ERROR)
    return
  end

  local extensions = config().extensions

  -- Metadata previewer when it can resolve a python and the script; otherwise the
  -- stock file previewer so the picker still works. preview.lua returns nil rather
  -- than failing, which keeps this decision in one place.
  local previewer = require("geovim.preview").new(opts) or conf.file_previewer(opts)

  pickers.new(opts, {
    prompt_title = "GeoVim",
    -- gen_from_file gives the entry a filename (so <CR> opens it), an ordinal
    -- (so the fuzzy sorter has something to match) and a path display. Without
    -- an entry_maker, `rg --files` output is a bare string Telescope cannot open.
    finder = finders.new_job(
      function()
        return M.find_command(extensions)
      end,
      make_entry.gen_from_file(opts),
      nil,
      opts.cwd
    ),
    previewer = previewer,
    sorter = conf.file_sorter(opts),
  }):find()
end

return M
