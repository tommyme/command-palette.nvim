local M = {}

-- Temporarily override TelescopePromptPrefix highlight for this picker,
-- restore it when the picker's prompt buffer is left.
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
  local title    = cfg.modes.files and cfg.modes.files.title or "  Find Files"
  local tel_opts = require("command-palette.config").telescope_for(cfg, "files")

  require("telescope.builtin").find_files(vim.tbl_extend("force", tel_opts, {
    prompt_title  = title,
    prompt_prefix = "/ ",   -- visual mode indicator
    default_text  = query,
    attach_mappings = function(prompt_bufnr, map)
      -- Blue-tinted prefix to signal "files" mode
      with_prefix_hl(prompt_bufnr, { fg = "#7aa2f7", bg = "#1e2d4d", bold = true })
      attach_switcher(prompt_bufnr, map)
      return true
    end,
  }))
end

return M
