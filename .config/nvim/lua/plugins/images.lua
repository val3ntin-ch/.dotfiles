return {
  {
    "folke/snacks.nvim",
    opts = {
      image = {
        enabled = true,
        -- Opening a document should not contact third-party image servers.
        resolve = function(_, src)
          if src:lower():match("^https?://") then
            return vim.fn.stdpath("config") .. "/remote-image.svg"
          end
        end,
      },
    },
  },
}
