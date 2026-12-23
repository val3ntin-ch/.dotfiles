return {
  -- prettierd (persistent daemon) instead of prettier (spins up a fresh
  -- process per file) — formatting.prettier extra defaults to plain prettier.
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        javascript = { "prettierd", "prettier", stop_after_first = true },
        javascriptreact = { "prettierd", "prettier", stop_after_first = true },
        typescript = { "prettierd", "prettier", stop_after_first = true },
        typescriptreact = { "prettierd", "prettier", stop_after_first = true },
        json = { "prettierd", "prettier", stop_after_first = true },
        jsonc = { "prettierd", "prettier", stop_after_first = true },
        css = { "prettierd", "prettier", stop_after_first = true },
        scss = { "prettierd", "prettier", stop_after_first = true },
        html = { "prettierd", "prettier", stop_after_first = true },
        markdown = { "prettierd", "prettier", stop_after_first = true },
        yaml = { "prettierd", "prettier", stop_after_first = true },
        graphql = { "prettierd", "prettier", stop_after_first = true },
      },
    },
  },

  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      -- Use Mason’s normal registry cache on open. :MasonUpdate still forces a refresh.
      opts.ui = opts.ui or {}
      opts.ui.check_outdated_packages_on_open = false
      vim.list_extend(opts.ensure_installed, { "prettierd" })
    end,
  },
}
