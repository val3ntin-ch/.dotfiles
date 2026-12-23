-- Keep the decoration-provider workaround for older builds (neovim#39772).
-- On 0.13+ preserve the native API even though hints start disabled.
if vim.fn.has("nvim-0.13") == 0 then
  package.loaded["vim.lsp.inlay_hint"] = {
    enable = function() end,
    is_enabled = function()
      return false
    end,
  }
end

-- bootstrap lazy.nvim, LazyVim and your plugins
require("config.lazy")
