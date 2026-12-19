return {
  -- Catppuccin Mocha — matches ghostty, herdr, fish, yazi
  {
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000,
    opts = {
      flavour = "mocha",
      integrations = {
        blink_cmp = true,
        gitsigns = true,
        mini = { enabled = true },
        native_lsp = {
          enabled = true,
          underlines = {
            errors = { "undercurl" },
            hints = { "undercurl" },
            warnings = { "undercurl" },
            information = { "undercurl" },
          },
        },
        treesitter = true,
        which_key = true,
      },
    },
  },
  {
    "navarasu/onedark.nvim",
    priority = 1000,
    opts = { style = "deep" },
  },

  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = function()
        if not pcall(vim.cmd.colorscheme, "catppuccin-mocha") then
          vim.cmd.colorscheme("onedark")
        end
      end,
    },
  },
}
