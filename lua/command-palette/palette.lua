--- Core orchestrator: mode detection, mode switching, picker lifecycle.
local M = {}

-- Registered modes: name -> { prefix, title, open }
M._modes = {}
-- Reverse lookup: prefix_char -> mode_name
M._prefix_map = {}
-- Re-entrancy guard: prevent double-switching from rapid TextChangedI events
M._switching = false

--- Register a mode handler.
---@param name string
---@param spec { prefix: string|nil, title: string, open: function }
function M.register_mode(name, spec)
  M._modes[name] = spec
  if spec.prefix then
    M._prefix_map[spec.prefix] = name
  end
end

--- Detect which mode the first character of text implies.
--- Returns (mode_name, query_without_prefix).
---@param text string
---@return string, string
function M.detect_mode(text)
  if text and #text > 0 then
    local first = text:sub(1, 1)
    local matched = M._prefix_map[first]
    if matched then
      return matched, text:sub(2)
    end
  end
  return "commands", text or ""
end

--- Decide whether to switch modes given the current prompt text.
---
--- Rules (inspired by obsidian-better-command-palette):
---   • commands → other : first character matches that mode's prefix
---   • other   → commands : text is completely empty (prefix was deleted)
---   • other   → other   : not allowed mid-session; must clear first
---
--- Returns (new_mode, query) or (nil, nil) when no switch is needed.
---@param current_mode string
---@param text string
---@return string|nil, string|nil
function M.resolve_switch(current_mode, text)
  local detected, stripped = M.detect_mode(text)

  if detected == current_mode then
    return nil, nil -- same mode, nothing to do
  end

  if current_mode == "commands" then
    -- Leaving commands: only when the first char is a known prefix
    return detected, stripped
  else
    -- In a non-commands mode: only revert to commands when the prompt is empty
    -- (i.e. the user deleted the prefix character).
    -- Typing "src" while in files mode stays in files mode.
    if text == "" then
      return "commands", ""
    end
    return nil, nil
  end
end

--- Create a mode-switching watcher for a telescope prompt buffer.
---
--- Usage inside attach_mappings:
---   attach_mappings = function(prompt_bufnr, map)
---     attach_switcher(prompt_bufnr, map)
---     return true
---   end
---
---@param current_mode_name string
---@param cfg table
---@return function  attach_switcher(prompt_bufnr, map)
function M.make_switcher(current_mode_name, cfg)
  return function(prompt_bufnr, map)
    -- ── TextChangedI: switch mode when the first character changes ──────
    local augroup = vim.api.nvim_create_augroup(
      "CommandPaletteSwitcher_" .. prompt_bufnr,
      { clear = true }
    )

    vim.api.nvim_create_autocmd("TextChangedI", {
      group  = augroup,
      buffer = prompt_bufnr,
      callback = function()
        if M._switching then return end

        vim.schedule(function()
          if not vim.api.nvim_buf_is_valid(prompt_bufnr) then return end

          local ok, action_state = pcall(require, "telescope.actions.state")
          if not ok then return end

          local text = action_state.get_current_line() or ""
          local new_mode, query = M.resolve_switch(current_mode_name, text)

          if not new_mode then return end

          M._switching = true
          local actions = require("telescope.actions")
          pcall(actions.close, prompt_bufnr)
          vim.schedule(function()
            M._switching = false
            M.open_mode(new_mode, query, cfg)
          end)
        end)
      end,
    })

    -- ── <BS> on empty prompt ─────────────────────────────────────────────
    -- TextChangedI does NOT fire when the prompt is already empty,
    -- so handle <BS> explicitly:
    --   • commands mode  → close the palette entirely
    --   • other modes    → switch back to commands mode
    if map then
      map("i", "<BS>", function()
        local ok, action_state = pcall(require, "telescope.actions.state")
        if not ok then return end

        local text = action_state.get_current_line() or ""
        if text == "" then
          local actions = require("telescope.actions")
          pcall(actions.close, prompt_bufnr)
          if current_mode_name ~= "commands" then
            vim.schedule(function()
              M.open_mode("commands", "", cfg)
            end)
          end
          -- commands mode: just close, nothing more
        else
          -- Prompt has content → normal backspace.
          -- "n" = no-remap, prevents re-triggering this handler.
          vim.api.nvim_feedkeys(
            vim.api.nvim_replace_termcodes("<BS>", true, false, true),
            "n", false
          )
        end
      end)
    end
  end
end

--- Open a mode picker.
---@param mode_name string
---@param query string
---@param cfg table
function M.open_mode(mode_name, query, cfg)
  local mode = M._modes[mode_name]
  if not mode then
    vim.notify("command-palette: unknown mode '" .. mode_name .. "'", vim.log.levels.WARN)
    return
  end
  local attach_switcher = M.make_switcher(mode_name, cfg)
  mode.open(query or "", attach_switcher, cfg)
end

--- Initialise all built-in modes and any buffered custom modes.
---@param cfg table
function M.init(cfg)
  local mode_specs = {
    commands = {
      prefix = nil,
      title  = "  Command Palette",
      open   = function(q, sw, c)
        require("command-palette.modes.commands").open(q, sw, c)
      end,
    },
    files = {
      prefix = cfg.modes.files   and cfg.modes.files.prefix   or "/",
      title  = cfg.modes.files   and cfg.modes.files.title    or "  Find Files",
      open   = function(q, sw, c)
        require("command-palette.modes.files").open(q, sw, c)
      end,
    },
    symbols = {
      prefix = cfg.modes.symbols and cfg.modes.symbols.prefix or "@",
      title  = cfg.modes.symbols and cfg.modes.symbols.title  or "  Go to Symbol",
      open   = function(q, sw, c)
        require("command-palette.modes.symbols").open(q, sw, c)
      end,
    },
    recent = {
      prefix = cfg.modes.recent  and cfg.modes.recent.prefix  or ">",
      title  = cfg.modes.recent  and cfg.modes.recent.title   or "  Recent Files",
      open   = function(q, sw, c)
        require("command-palette.modes.recent").open(q, sw, c)
      end,
    },
    history = {
      prefix = cfg.modes.history and cfg.modes.history.prefix or "!",
      title  = cfg.modes.history and cfg.modes.history.title  or "  Command History",
      open   = function(q, sw, c)
        require("command-palette.modes.history").open(q, sw, c)
      end,
    },
  }

  for name, spec in pairs(mode_specs) do
    M.register_mode(name, spec)
  end

  -- Register any modes buffered before setup() was called
  local cp = require("command-palette")
  for name, spec in pairs(cp._extra_modes or {}) do
    M.register_mode(name, spec)
  end
end

return M
