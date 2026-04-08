local M = {}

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
  local title    = cfg.modes.recent and cfg.modes.recent.title or "  Recent Files"
  local tel_opts = require("command-palette.config").telescope_for(cfg, "recent")

  require("telescope.builtin").oldfiles(vim.tbl_extend("force", tel_opts, {
    prompt_title  = title,
    prompt_prefix = "> ",   -- visual mode indicator
    default_text  = query,
    attach_mappings = function(prompt_bufnr, map)
      -- Amber-tinted prefix to signal "recent" mode
      with_prefix_hl(prompt_bufnr, { fg = "#e0af68", bg = "#3d2e00", bold = true })
      attach_switcher(prompt_bufnr, map)
      return true
    end,
  }))
end

return M
