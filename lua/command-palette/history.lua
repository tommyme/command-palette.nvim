--- Command Palette history: persists executed commands across sessions.
---
--- Storage: ~/.local/share/nvim/command-palette-history.json
--- Each entry: { label, cmd, source, rhs }
---   label  – display name
---   cmd    – ":w", "<leader>p", etc.  (used for display + fallback exec)
---   source – original source tag ("user", "keymap", "cmd", …)
---   rhs    – string rhs for keymap entries (nil for :commands)
---
--- Lua-callback keymaps are kept in memory only (can't be JSON-serialised);
--- they are stored in _mem_actions keyed by label.

local M = {}

local FILE      = vim.fn.stdpath("data") .. "/command-palette-history.json"
local MAX_ITEMS = 50

-- In-memory cache of the persisted list
local _history = nil
-- Runtime-only Lua callbacks: label -> function
local _mem_actions = {}

-- Weak-keyed set of make_action wrappers.
-- Used by add() to avoid caching a wrapper as a real callback,
-- which would create a self-referential call loop.
-- Keys are weak so wrappers can be garbage-collected normally.
local _wrappers = setmetatable({}, { __mode = "k" })

-- ── persistence ────────────────────────────────────────────────────────────

local function load()
  if _history then return _history end
  local ok, result = pcall(function()
    local f = io.open(FILE, "r")
    if not f then return {} end
    local raw = f:read("*a")
    f:close()
    return vim.json.decode(raw) or {}
  end)
  _history = (ok and type(result) == "table") and result or {}
  return _history
end

local function save()
  if not _history then return end
  pcall(function()
    local f = io.open(FILE, "w")
    if not f then return end
    f:write(vim.json.encode(_history))
    f:close()
  end)
end

-- ── public API ─────────────────────────────────────────────────────────────

--- Record a command-palette execution in history.
---@param item table  The entry table from modes/commands.lua
function M.add(item)
  local hist = load()

  -- Remove existing entry with the same label (dedup → move to top)
  for i = #hist, 1, -1 do
    if hist[i].label == item.label then
      table.remove(hist, i)
    end
  end

  -- Persist only what can be serialised
  local record = {
    label  = item.label  or "",
    cmd    = item.cmd    or "",
    source = item.source or "",
    rhs    = item.rhs,   -- string rhs for keymaps (may be nil)
  }
  table.insert(hist, 1, record)

  -- Trim to max size
  while #hist > MAX_ITEMS do
    table.remove(hist)
  end

  -- Cache Lua callback separately (not serialisable).
  -- Skip make_action wrappers: storing them would create a self-referential
  -- loop (wrapper → _mem_actions[label] → wrapper → …) on re-execution.
  if item.action and not _wrappers[item.action] then
    _mem_actions[item.label] = item.action
  end

  save()
end

--- Return all history entries, most-recent first.
---@return table[]
function M.get()
  return load()
end

--- Clear the entire history (both on-disk and in-memory).
function M.clear()
  _history     = {}
  _mem_actions = {}
  save()
end

--- Build an executable action for a history record.
--- Tries (in order): cached Lua callback → string rhs → cmd.
---@param record table
---@return function
function M.make_action(record)
  local fn = function()
    -- 1. Cached Lua callback (survives only within the current session)
    local cb = _mem_actions[record.label]
    if cb then
      cb()
      return
    end

    -- 2. Keymap with a string rhs
    if record.rhs and record.rhs ~= "" then
      vim.api.nvim_feedkeys(
        vim.api.nvim_replace_termcodes(record.rhs, true, false, true),
        "m", false
      )
      return
    end

    -- 3. Ex command
    if record.cmd and record.cmd:sub(1, 1) == ":" then
      local cmd_str = record.cmd:sub(2)
      vim.fn.histadd("cmd", cmd_str)
      local ok, err = pcall(vim.cmd, cmd_str)
      if not ok then
        vim.notify("command-palette: " .. tostring(err), vim.log.levels.ERROR)
      end
      return
    end

    -- 4. Feed cmd as keys (lhs fallback)
    if record.cmd and record.cmd ~= "" then
      vim.api.nvim_feedkeys(
        vim.api.nvim_replace_termcodes(record.cmd, true, false, true),
        "m", false
      )
    end
  end
  _wrappers[fn] = true  -- register so add() won't cache this as a real callback
  return fn
end

return M
