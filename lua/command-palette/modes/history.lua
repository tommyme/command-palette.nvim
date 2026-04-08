--- History mode: shows only command-palette execution history.
local M = {}
local history = require("command-palette.history")

local COL1 = 36
local COL2 = 22

local function pad(s, width)
  s = tostring(s or "")
  if #s >= width then return s:sub(1, width - 1) .. " " end
  return s .. string.rep(" ", width - #s)
end

local function make_display(item)
  local col1 = pad(item.label,  COL1)
  local col2 = pad(item.cmd,    COL2)
  local col3 = "[" .. (item.source or "?") .. "]"
  local line  = col1 .. col2 .. col3
  local hl = {
    { { 0, COL1 },                             "TelescopeResultsNumber" },
    { { COL1, COL1 + #col2 },                  "TelescopeResultsSpecialComment" },
    { { COL1 + COL2, COL1 + COL2 + #col3 },    "TelescopeResultsNumber" },
  }
  return line, hl
end

local function with_prefix_hl(prompt_bufnr, hl_opts)
  local orig = vim.api.nvim_get_hl(0, { name = "TelescopePromptPrefix", link = false })
  vim.api.nvim_set_hl(0, "TelescopePromptPrefix", hl_opts)
  vim.api.nvim_create_autocmd({ "BufLeave", "BufWipeout" }, {
    buffer = prompt_bufnr,
    once   = true,
    callback = function()
      vim.api.nvim_set_hl(0, "TelescopePromptPrefix", orig)
    end,
  })
end

---@param query string
---@param attach_switcher function
---@param cfg table
function M.open(query, attach_switcher, cfg)
  local records = history.get()

  if #records == 0 then
    vim.notify("Command Palette: no history yet.", vim.log.levels.INFO)
    return
  end

  local pickers      = require("telescope.pickers")
  local finders      = require("telescope.finders")
  local conf         = require("telescope.config").values
  local actions      = require("telescope.actions")
  local action_state = require("telescope.actions.state")

  local entries = {}
  for _, rec in ipairs(records) do
    table.insert(entries, {
      label   = rec.label,
      cmd     = rec.cmd,
      source  = rec.source,
      action  = history.make_action(rec),
      ordinal = rec.label .. " " .. rec.cmd,
    })
  end

  local tel_opts = require("command-palette.config").telescope_for(cfg, "history")
  local title    = cfg.modes.history and cfg.modes.history.title or "  Command History"

  pickers.new(tel_opts, {
    previewer     = false,  -- no file preview for history list
    prompt_title  = title,
    prompt_prefix = "! ",
    default_text  = query,
    finder = finders.new_table({
      results = entries,
      entry_maker = function(item)
        return {
          value   = item,
          display = function(e) return make_display(e.value) end,
          ordinal = item.ordinal,
        }
      end,
    }),
    sorter = conf.generic_sorter(tel_opts),
    attach_mappings = function(prompt_bufnr, map)
      -- Magenta/purple prefix to distinguish history mode
      with_prefix_hl(prompt_bufnr, { fg = "#bb9af7", bg = "#2d1f4e", bold = true })
      attach_switcher(prompt_bufnr, map)

      actions.select_default:replace(function()
        local sel = action_state.get_selected_entry()
        actions.close(prompt_bufnr)
        if sel then
          -- Re-add to bump it to top of history
          history.add(sel.value)
          vim.schedule(function() sel.value.action() end)
        end
      end)

      return true
    end,
  }):find()
end

return M
