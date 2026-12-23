return {
  -- disable latex rendering (not used, silences render-markdown + snacks warnings)
  {
    "MeanderingProgrammer/render-markdown.nvim",
    opts = { latex = { enabled = false } },
  },

  -- disable snacks auto-generating a lazygit theme — use our ~/.config/lazygit/config.yml
  {
    "folke/snacks.nvim",
    opts = {
      lazygit = { configure = false },
    },
  },

  -- auto-close and auto-rename JSX/HTML tags
  {
    "windwp/nvim-ts-autotag",
    opts = {},
  },

  -- extra treesitter parsers (docker handled by lang.docker extra)
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      vim.list_extend(opts.ensure_installed, {
        "css",
        "scss",
        "graphql",
        "html",
      })
    end,
  },

  -- css + html + graphql + emmet LSPs
  {
    "neovim/nvim-lspconfig",
    opts = {
      -- Keep this aligned with the crash guard in init.lua.
      inlay_hints = { enabled = false },
      servers = {
        cssls = {},
        html = {},
        graphql = { workspace_required = true, root_dir = require("config.web_root")("graphql") },
        tailwindcss = { workspace_required = true, root_dir = require("config.web_root")("tailwindcss") },
        -- js/ts/jsx/tsx removed: emmet treats nearly any keystroke as a
        -- possible abbreviation, flooding every JS/TS completion with tags.
        emmet_ls = {
          filetypes = { "html", "css", "scss" },
        },
      },
    },
  },

  -- friendly-snippets registers JS/TS snippets under "javascript"/"typescript"
  -- only — without this, jsx/tsx get zero snippet completions since blink.cmp
  -- doesn't know javascriptreact/typescriptreact should inherit them.
  {
    "saghen/blink.cmp",
    opts = {
      sources = {
        providers = {
          snippets = {
            opts = {
              extended_filetypes = {
                javascriptreact = { "javascript" },
                typescriptreact = { "typescript" },
              },
            },
          },
        },
      },
    },
  },
}
