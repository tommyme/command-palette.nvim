# command-palette.nvim

A VSCode-style command palette for Neovim, built on telescope.nvim.
Supports multiple switchable modes, custom command labels, persistent history, and a registration API for third-party extension.

---

## Table of Contents

1. [Quick Start](#quick-start)
2. [Registering Commands](#registering-commands)
3. [Adding a New Mode (Palette)](#adding-a-new-mode-palette)
4. [Configuration Reference](#configuration-reference)
5. [Public API](#public-api)
6. [Built-in Modes](#built-in-modes)
7. [Mode Switching Rules](#mode-switching-rules)
8. [History Persistence](#history-persistence)
9. [Layout Customisation](#layout-customisation)

---

## Quick Start

```lua
-- lua/plugins/command-palette.lua
return {
  {
    dir          = vim.fn.stdpath("config") .. "/local-plugins/command-palette",
    name         = "command-palette",
    dependencies = { "nvim-telescope/telescope.nvim", "nvim-lua/plenary.nvim" },
    keys = {
      { "<leader>p", function() require("command-palette").open() end, desc = "Command Palette" },
    },
    opts = {
      keymap   = false,   -- keymap handled by `keys` above
      commands = { ... }, -- see Registering Commands
    },
    config = function(_, opts)
      require("command-palette").setup(opts)
    end,
  },
}
```

---

## Registering Commands

Commands are shown in the default **Command Palette** mode. They appear at the top of the list, above keymaps and built-in vim commands.

### Via `opts.commands` (recommended)

Define commands in the lazy.nvim spec:

```lua
opts = {
  commands = {
    -- Ex command with a label
    { cmd = ":w",   label = "Save File" },
    { cmd = ":Lazy", label = "Plugin Manager", desc = "Open lazy.nvim UI" },

    -- Lua function (action)
    {
      label  = "Toggle Line Numbers",
      action = function()
        vim.wo.number = not vim.wo.number
      end,
    },

    -- Both cmd and action — action takes priority when executing;
    -- cmd is shown in the second display column
    {
      cmd    = ":MyCmd",
      label  = "Do Something",
      action = function() vim.cmd("MyCmd with args") end,
    },
  },
}
```

**Fields:**

| Field    | Type       | Required | Description                                                   |
|----------|------------|----------|---------------------------------------------------------------|
| `label`  | `string`   | Yes      | Display name in the palette (first column)                    |
| `cmd`    | `string`   | No       | Shown in the second column; executed if no `action`           |
| `action` | `function` | No       | Lua callback; takes priority over `cmd` when executing        |
| `desc`   | `string`   | No       | Reserved for future subtitle display; used in fuzzy search    |

### Via the Lua API (runtime registration)

Call `register_mode` for custom modes (see below), or add entries directly to the `opts.commands` table before `setup()` is called.

For plugins that want to inject commands after `setup()`, the recommended pattern is to append to the config's commands table before the picker opens — there is currently no `add_command()` runtime API; the picker re-builds entries on every open, so simply modifying `require("command-palette")._config.commands` at any point works:

```lua
-- From another plugin's setup or init
vim.api.nvim_create_autocmd("User", {
  pattern = "VeryLazy",
  once = true,
  callback = function()
    local cp = require("command-palette")
    if cp._config then
      table.insert(cp._config.commands, {
        label  = "My Plugin Action",
        action = function() require("my-plugin").do_thing() end,
      })
    end
  end,
})
```

---

## Adding a New Mode (Palette)

A **mode** is a named picker that the user reaches by typing a prefix character (e.g. `/` for files, `@` for symbols). Each mode is fully self-contained.

### Minimal example

```lua
require("command-palette").register_mode("grep", {
  prefix = "?",           -- character that triggers this mode from commands mode
  title  = "  Live Grep", -- telescope prompt_title

  ---@param query string          text after the prefix is stripped
  ---@param attach_switcher function  call this inside attach_mappings (see below)
  ---@param cfg table             merged plugin config
  open = function(query, attach_switcher, cfg)
    require("telescope.builtin").live_grep({
      default_text = query,
      attach_mappings = function(prompt_bufnr, map)
        attach_switcher(prompt_bufnr, map)  -- ← mandatory
        return true                         -- ← mandatory
      end,
    })
  end,
})
```

**`register_mode` can be called before or after `setup()`** — modes buffered before `setup()` are applied during `palette.init()`.

### `attach_switcher` contract

`attach_switcher(prompt_bufnr, map)` does two things:

1. Registers a `TextChangedI` autocmd that watches the prompt and switches modes when the first character changes.
2. Maps `<BS>` so that deleting the prefix on an empty prompt returns to **commands** mode (or closes the palette if already in commands mode).

You **must** call it inside every mode's `attach_mappings` and **must** return `true` from `attach_mappings`. Omitting `return true` disables all default telescope key bindings.

### Full custom picker example

If you need a custom entry display (like the built-in commands mode):

```lua
require("command-palette").register_mode("bookmarks", {
  prefix = "#",
  title  = "  Bookmarks",
  open = function(query, attach_switcher, cfg)
    local pickers      = require("telescope.pickers")
    local finders      = require("telescope.finders")
    local conf         = require("telescope.config").values
    local actions      = require("telescope.actions")
    local action_state = require("telescope.actions.state")

    -- Resolve layout from config (respects per-mode telescope overrides)
    local tel_opts = require("command-palette.config").telescope_for(cfg, "bookmarks")

    pickers.new(tel_opts, {
      prompt_title = "  Bookmarks",
      previewer    = false,
      finder = finders.new_table({
        results = { { name = "My File", path = "/path/to/file" } },
        entry_maker = function(item)
          return {
            value   = item,
            display = item.name,
            ordinal = item.name,  -- must be a non-nil string for the sorter
          }
        end,
      }),
      sorter = conf.generic_sorter(tel_opts),
      attach_mappings = function(prompt_bufnr, map)
        attach_switcher(prompt_bufnr, map)   -- ← mandatory

        actions.select_default:replace(function()
          local sel = action_state.get_selected_entry()
          actions.close(prompt_bufnr)
          if sel then
            vim.schedule(function()
              vim.cmd("edit " .. sel.value.path)
            end)
          end
        end)

        return true  -- ← mandatory
      end,
    }):find()
  end,
})
```

### Adding a layout config for your mode

Modes that pass `tel_opts` from `config.telescope_for()` automatically inherit the global `cfg.telescope` base. To supply a per-mode override, add it to your plugin spec's `opts.modes`:

```lua
opts = {
  modes = {
    bookmarks = {
      telescope = {
        layout_strategy = "horizontal",
        layout_config   = {
          width         = 0.80,
          height        = 0.75,
          preview_width = 0.50,
          mirror        = false,  -- keep prompt on the left for horizontal layout
        },
      },
    },
  },
}
```

> **Important:** If your mode uses `layout_strategy = "horizontal"`, always set `mirror = false` in `layout_config`.
> The global base uses `mirror = true` (vertical, prompt-at-bottom). Deep-merge will inherit it unless you override explicitly.

### Prompt colour indicator

Each built-in mode colours the `TelescopePromptPrefix` highlight temporarily to give a visual cue. Do the same in your mode for consistency:

```lua
open = function(query, attach_switcher, cfg)
  require("telescope.builtin").live_grep(vim.tbl_extend("force", tel_opts, {
    prompt_prefix = "? ",
    attach_mappings = function(prompt_bufnr, map)
      -- Save original highlight, override, restore on BufLeave
      local orig = vim.api.nvim_get_hl(0, { name = "TelescopePromptPrefix", link = false })
      vim.api.nvim_set_hl(0, "TelescopePromptPrefix", { fg = "#f7768e", bg = "#4d1e2d", bold = true })
      vim.api.nvim_create_autocmd({ "BufLeave", "BufWipeout" }, {
        buffer = prompt_bufnr, once = true,
        callback = function()
          vim.api.nvim_set_hl(0, "TelescopePromptPrefix", orig)
        end,
      })

      attach_switcher(prompt_bufnr, map)
      return true
    end,
  }))
end,
```

---

## Configuration Reference

```lua
opts = {
  -- Keymap to open the palette. Set to false if you manage keymaps via `keys =`.
  keymap = "<leader>p",

  -- User-defined commands (see Registering Commands above)
  commands = {},

  -- Include Neovim user commands (:command) in the list
  include_vim_commands = true,

  -- Include normal/visual keymaps that have a non-empty `desc`
  include_keymaps = true,

  -- Global telescope layout base — applied to all modes unless overridden.
  -- Uses vertical layout with prompt at the bottom (mirror = true).
  telescope = {
    layout_strategy = "vertical",
    layout_config = {
      width  = 0.65,
      height = 0.55,
      mirror = true,
    },
  },

  -- Per-mode overrides — deep-merged on top of the global telescope base.
  modes = {
    files = {
      prefix = "/",
      title  = "  Find Files",
      telescope = {
        layout_strategy = "horizontal",
        layout_config = { width = 0.92, height = 0.85, preview_width = 0.60, mirror = false },
      },
    },
    symbols = {
      prefix = "@",
      title  = "  Go to Symbol",
      telescope = { ... },
    },
    recent = {
      prefix = ">",
      title  = "  Recent Files",
      telescope = { ... },
    },
    history = {
      prefix = "!",
      title  = "  Command History",
      telescope = { layout_strategy = "vertical", layout_config = { width = 0.65, height = 0.55, mirror = true } },
    },
    -- Custom modes can also have layout config here (keyed by mode name)
    grep = {
      telescope = { ... },
    },
  },
}
```

---

## Public API

```lua
local cp = require("command-palette")

-- Initialise the plugin. Call once from your lazy.nvim config function.
cp.setup(opts)

-- Open the palette.
-- mode  (string|nil) — "commands", "files", "symbols", "recent", "history", or any registered mode
-- query (string|nil) — pre-fill the prompt
cp.open(mode, query)

-- Shortcuts
cp.open()              -- commands mode, empty query
cp.open("files", "src") -- files mode, pre-filled with "src"
cp.open_history()      -- equivalent to cp.open("history")

-- Register a custom mode (can be called before or after setup)
cp.register_mode(name, spec)

-- Clear persistent history
cp.clear_history()
```

---

## Built-in Modes

| Mode       | Prefix | Colour      | Underlying picker                                        |
|------------|--------|-------------|----------------------------------------------------------|
| `commands` | —      | (default)   | Custom `pickers.new()` — user cmds, keymaps, vim commands |
| `files`    | `/`    | Blue        | `telescope.builtin.find_files`                           |
| `symbols`  | `@`    | Green       | `lsp_document_symbols` (treesitter fallback)             |
| `recent`   | `>`    | Amber       | `telescope.builtin.oldfiles`                             |
| `history`  | `!`    | Purple      | Custom picker — command-palette execution history only   |

Two built-in entries always appear at the bottom of the **commands** list:

- **Command History** — opens the `history` mode directly
- **Clear Command History** — wipes the history file

---

## Mode Switching Rules

Switching is asymmetric and intentional:

| From         | To           | Trigger                                             |
|--------------|--------------|-----------------------------------------------------|
| `commands`   | any mode     | First character matches that mode's prefix          |
| any mode     | `commands`   | Prompt becomes completely empty (prefix deleted)    |
| non-commands | non-commands | Not allowed; must clear first → goes to commands    |

`<BS>` on an already-empty prompt:
- In `commands` mode → **closes** the palette
- In any other mode → **returns** to `commands` mode

---

## History Persistence

Executed commands are stored in:

```
~/.local/share/nvim/command-palette-history.json
```

Up to 50 entries are kept. Each entry stores `label`, `cmd`, `source`, and `rhs` (string rhs for keymaps).

**Lua-callback actions** (`action = function() ... end`) are cached in memory only — they survive within a session but cannot be re-executed after a restart. On restart, the fallback chain is: `rhs` feedkeys → ex command → lhs feedkeys.

History entries appear at the top of the commands mode list (highlighted in a warm colour) and re-executing them bumps them back to the top.
