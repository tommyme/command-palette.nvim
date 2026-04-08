--- command-palette.nvim
--- Public API: setup(), open(), register_mode()
local M = {}

M._config      = nil   -- set by setup()
M._extra_modes = {}    -- modes registered before setup() is called

--- Configure and activate the plugin.
---@param opts table|nil  See config.lua for available options.
function M.setup(opts)
  local config  = require("command-palette.config")
  local palette = require("command-palette.palette")

  M._config = config.merge(opts)
  palette.init(M._config)

  -- Register the keymap (unless disabled)
  if M._config.keymap then
    vim.keymap.set("n", M._config.keymap, function()
      M.open()
    end, { desc = "Command Palette", silent = true, noremap = true })
  end
end

--- Open the palette, optionally starting in a specific mode with an initial query.
---@param mode string|nil   e.g. "commands", "files", "symbols", "recent"
---@param query string|nil  pre-fill the prompt
function M.open(mode, query)
  if not M._config then
    vim.notify("command-palette: call setup() first", vim.log.levels.ERROR)
    return
  end
  require("command-palette.palette").open_mode(
    mode or "commands",
    query or "",
    M._config
  )
end

--- Register a custom mode.
--- Can be called before or after setup().
---
--- Example:
---   require("command-palette").register_mode("grep", {
---     prefix = "?",
---     title  = "Live Grep",
---     open   = function(query, attach_switcher, cfg)
---       require("telescope.builtin").live_grep({
---         default_text = query,
---         attach_mappings = function(bufnr)
---           attach_switcher(bufnr)
---           return true
---         end,
---       })
---     end,
---   })
---
---@param name string
---@param spec { prefix: string, title: string, open: function }
function M.register_mode(name, spec)
  if M._config then
    require("command-palette.palette").register_mode(name, spec)
  else
    M._extra_modes[name] = spec
  end
end

--- Open the history palette directly (shortcut for open("history")).
function M.open_history()
  M.open("history")
end

--- Clear the command-palette history (in-memory + on-disk).
function M.clear_history()
  require("command-palette.history").clear()
  vim.notify("Command Palette: history cleared.", vim.log.levels.INFO)
end

--- Reload the plugin from disk — useful during development.
--- Unloads every command-palette.* module, then re-runs setup() with the
--- same config that was active before the reload.
function M.reload()
  -- Snapshot the live config before we wipe the modules
  local saved_opts = M._config

  -- Unload every command-palette module so require() re-reads the files
  for key in pairs(package.loaded) do
    if key == "command-palette" or key:match("^command%-palette%.") then
      package.loaded[key] = nil
    end
  end

  -- Re-bootstrap with the saved config
  local cp = require("command-palette")
  cp.setup(saved_opts)
  vim.notify("Command Palette reloaded.", vim.log.levels.INFO)
end

return M
