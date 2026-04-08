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

local function has_lsp()
  local fn = vim.lsp.get_active_clients or vim.lsp.buf_get_clients
  return #fn({ bufnr = 0 }) > 0
end

---@param query string
---@param attach_switcher function
---@param cfg table
function M.open(query, attach_switcher, cfg)
  local title    = cfg.modes.symbols and cfg.modes.symbols.title or "  Go to Symbol"
  local tel_opts = require("command-palette.config").telescope_for(cfg, "symbols")

  local common = vim.tbl_extend("force", tel_opts, {
    prompt_title  = title,
    prompt_prefix = "@ ",   -- visual mode indicator
    default_text  = query,
    attach_mappings = function(prompt_bufnr, map)
      -- Green-tinted prefix to signal "symbols" mode
      with_prefix_hl(prompt_bufnr, { fg = "#9ece6a", bg = "#1a3020", bold = true })
      attach_switcher(prompt_bufnr, map)
      return true
    end,
  })

  if has_lsp() then
    local ok = pcall(require("telescope.builtin").lsp_document_symbols, common)
    if not ok then
      pcall(require("telescope.builtin").treesitter, common)
    end
  else
    pcall(require("telescope.builtin").treesitter, common)
  end
end

return M
