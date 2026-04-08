local M = {}

M.defaults = {
  keymap = "<leader>p",

  modes = {
    files = {
      prefix = "/",
      title  = "  Find Files",
      telescope = {
        layout_strategy = "horizontal",
        layout_config = {
          width         = 0.92,
          height        = 0.85,
          preview_width = 0.60,
          mirror        = false,  -- keep prompt on the left
        },
      },
    },
    symbols = {
      prefix = "@",
      title  = "  Go to Symbol",
      telescope = {
        layout_strategy = "horizontal",
        layout_config = {
          width         = 0.92,
          height        = 0.85,
          preview_width = 0.60,
          mirror        = false,
        },
      },
    },
    recent = {
      prefix = ">",
      title  = "  Recent Files",
      telescope = {
        layout_strategy = "horizontal",
        layout_config = {
          width         = 0.92,
          height        = 0.85,
          preview_width = 0.60,
          mirror        = false,
        },
      },
    },
    history = {
      prefix = "!",
      title  = "  Command History",
      telescope = {
        layout_strategy = "vertical",
        layout_config = {
          width  = 0.65,
          height = 0.55,
          mirror = true,  -- prompt at bottom, results above
        },
      },
    },
  },

  commands = {},
  include_vim_commands = true,
  include_keymaps = true,

  -- Global telescope base — used directly for commands mode.
  -- vertical + mirror=true: prompt at bottom, results above, single window.
  telescope = {
    layout_strategy = "vertical",
    layout_config = {
      width  = 0.65,
      height = 0.55,
      mirror = true,
    },
  },
}

function M.merge(user_opts)
  local result = vim.tbl_deep_extend("force", {}, M.defaults)
  if user_opts then
    result = vim.tbl_deep_extend("force", result, user_opts)
    if user_opts.commands then
      result.commands = user_opts.commands
    end
  end
  return result
end

--- Resolve telescope options for a mode (per-mode merged on top of global).
---@param cfg table
---@param mode_name string
---@return table
function M.telescope_for(cfg, mode_name)
  local base     = vim.tbl_deep_extend("force", {}, cfg.telescope or {})
  local mode_cfg = cfg.modes[mode_name]
  local mode_tel = mode_cfg and mode_cfg.telescope or {}
  return vim.tbl_deep_extend("force", base, mode_tel)
end

return M
