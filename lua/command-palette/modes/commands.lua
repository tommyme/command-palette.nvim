--- Commands mode: custom telescope picker with 3-column display.
local M = {}
local history = require("command-palette.history")

-- Column widths for the display table
local COL1 = 36  -- label
local COL2 = 22  -- cmd / keymap hint

local function pad(s, width)
  s = tostring(s or "")
  if #s >= width then
    return s:sub(1, width - 1) .. " "
  end
  return s .. string.rep(" ", width - #s)
end

--- User-defined commands from config.commands
local function gather_user(cfg)
  local out = {}
  for _, item in ipairs(cfg.commands or {}) do
    table.insert(out, {
      label   = item.label or item.cmd or "?",
      cmd     = item.cmd or "",
      source  = "[user]",
      action  = item.action,
      ordinal = (item.label or "") .. " " .. (item.cmd or "") .. " " .. (item.desc or ""),
    })
  end
  return out
end

--- Keymaps that carry a non-empty desc (normal + visual mode)
local function gather_keymaps()
  local out, seen = {}, {}
  for _, mode in ipairs({ "n", "v", "x" }) do
    for _, m in ipairs(vim.api.nvim_get_keymap(mode)) do
      if m.desc and m.desc ~= "" then
        local key = m.lhs .. "|" .. m.desc
        if not seen[key] then
          seen[key] = true
          local lhs_display = (vim.fn.keytrans and vim.fn.keytrans(m.lhs)) or m.lhs
          -- Capture callback/rhs now; closures over loop vars are tricky
          local cb  = m.callback            -- Lua function, if any
          local rhs = m.rhs                 -- string rhs, if any
          local lhs = m.lhs                 -- raw lhs as fallback
          table.insert(out, {
            label   = m.desc,
            cmd     = lhs_display,
            source  = "[keymap]",
            action  = function()
              if cb then
                -- Direct Lua callback — most reliable, no feedkeys needed
                cb()
              elseif rhs and rhs ~= "" then
                -- Feed the mapped-to keys (rhs), with remapping allowed ("m")
                vim.api.nvim_feedkeys(
                  vim.api.nvim_replace_termcodes(rhs, true, false, true),
                  "m", false
                )
              else
                -- Last resort: feed lhs with remapping so <leader> resolves
                vim.api.nvim_feedkeys(
                  vim.api.nvim_replace_termcodes(lhs, true, false, true),
                  "m", false
                )
              end
            end,
            ordinal = m.desc .. " " .. lhs_display,
          })
        end
      end
    end
  end
  return out
end

--- Neovim user-defined commands (:command)
local function gather_vim_commands()
  local out = {}
  local ok, cmds = pcall(vim.api.nvim_get_commands, {})
  if not ok then return out end
  for name, info in pairs(cmds) do
    table.insert(out, {
      label   = name,
      cmd     = ":" .. name,
      source  = "[cmd]",
      action  = nil,
      ordinal = name .. " :" .. name .. " " .. (info.definition or ""),
    })
  end
  return out
end

local function build_entries(cfg)
  local all = {}

  -- ── History entries (top section, most-recent first) ─────────────────
  for _, rec in ipairs(history.get()) do
    table.insert(all, {
      label   = rec.label,
      cmd     = rec.cmd,
      source  = "[history]",
      action  = history.make_action(rec),
      ordinal = rec.label .. " " .. rec.cmd,
      is_history = true,
    })
  end

  -- ── Regular sources ───────────────────────────────────────────────────
  for _, e in ipairs(gather_user(cfg))         do table.insert(all, e) end
  if cfg.include_keymaps      ~= false then
    for _, e in ipairs(gather_keymaps())        do table.insert(all, e) end
  end
  if cfg.include_vim_commands ~= false then
    for _, e in ipairs(gather_vim_commands())   do table.insert(all, e) end
  end

  -- ── Built-in palette commands (always present) ────────────────────────
  table.insert(all, {
    label   = "Command History",
    cmd     = "",
    source  = "[palette]",
    action  = function()
      require("command-palette").open("history")
    end,
    ordinal = "command history palette",
  })
  table.insert(all, {
    label   = "Clear Command History",
    cmd     = "",
    source  = "[palette]",
    action  = function()
      history.clear()
      vim.notify("Command Palette: history cleared.", vim.log.levels.INFO)
    end,
    ordinal = "clear command history palette",
  })
  table.insert(all, {
    label   = "Reload Command Palette",
    cmd     = ":lua require('command-palette').reload()",
    source  = "[palette]",
    action  = function()
      require("command-palette").reload()
    end,
    ordinal = "reload command palette plugin",
  })

  return all
end

--- Build the display string + highlight regions for one entry.
local function make_display(item)
  local col1 = pad(item.label,  COL1)
  local col2 = pad(item.cmd,    COL2)
  local col3 = item.source or ""
  local line  = col1 .. col2 .. col3

  local hl
  if item.is_history then
    -- History entries: label in a warm highlight, tag in a distinct color
    hl = {
      { { 0, COL1 },                             "TelescopeResultsNumber" },
      { { COL1, COL1 + #col2 },                  "TelescopeResultsSpecialComment" },
      { { COL1 + COL2, COL1 + COL2 + #col3 },    "TelescopeResultsNumber" },
    }
  else
    hl = {
      { { COL1, COL1 + #col2 },                  "TelescopeResultsSpecialComment" },
      { { COL1 + COL2, COL1 + COL2 + #col3 },    "Comment" },
    }
  end
  return line, hl
end

--- Execute a palette entry after the picker closes, then record in history.
local function execute(item)
  -- Don't double-record: history items re-use make_action which handles exec.
  -- We still want to bump them to the top of history on re-execution.
  history.add(item)

  if item.action then
    item.action()
  elseif item.cmd and item.cmd ~= "" then
    if item.cmd:sub(1, 1) == ":" then
      local cmd_str = item.cmd:sub(2)
      vim.fn.histadd("cmd", cmd_str)
      local ok, err = pcall(vim.cmd, cmd_str)
      if not ok then
        vim.notify("command-palette: " .. tostring(err), vim.log.levels.ERROR)
      end
    else
      -- keymap entry: feed rhs/lhs
      local keys = vim.api.nvim_replace_termcodes(item.cmd, true, false, true)
      vim.api.nvim_feedkeys(keys, "n", false)
    end
  end
end

---@param query string
---@param attach_switcher function
---@param cfg table
function M.open(query, attach_switcher, cfg)
  local ok_tel = pcall(require, "telescope")
  if not ok_tel then
    vim.notify("command-palette: telescope.nvim is required", vim.log.levels.ERROR)
    return
  end

  local pickers      = require("telescope.pickers")
  local finders      = require("telescope.finders")
  local conf         = require("telescope.config").values
  local actions      = require("telescope.actions")
  local action_state = require("telescope.actions.state")

  local entries      = build_entries(cfg)
  local tel_opts     = require("command-palette.config").telescope_for(cfg, "commands")

  pickers.new(tel_opts, {
    previewer    = false,  -- no file preview for command list
    prompt_title = "  Command Palette",
    default_text = query,
    finder = finders.new_table({
      results = entries,
      entry_maker = function(item)
        return {
          value   = item,
          display = function(e) return make_display(e.value) end,
          ordinal = item.ordinal or "",
        }
      end,
    }),
    sorter = conf.generic_sorter(tel_opts),
    attach_mappings = function(prompt_bufnr, map)
      attach_switcher(prompt_bufnr, map)

      actions.select_default:replace(function()
        local sel = action_state.get_selected_entry()
        actions.close(prompt_bufnr)
        if sel then
          vim.schedule(function() execute(sel.value) end)
        end
      end)

      return true  -- keep all default telescope bindings
    end,
  }):find()
end

return M
