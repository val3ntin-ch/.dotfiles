-- The LazyVim TypeScript extra registers the JS adapters and launch configs.
local function runtime()
  local runners = { "tsx", "ts-node" }
  for dir in vim.fs.parents(vim.api.nvim_buf_get_name(0)) do
    for _, name in ipairs(runners) do
      local bin = vim.fs.joinpath(dir, "node_modules", ".bin", name)
      if vim.fn.executable(bin) == 1 then
        return bin
      end
    end
    if vim.uv.fs_stat(dir .. "/.git") then
      break
    end
  end
  for _, name in ipairs(runners) do
    if vim.fn.executable(name) == 1 then
      return vim.fn.exepath(name)
    end
  end
  vim.notify("TypeScript launch requires tsx or ts-node in the project or PATH", vim.log.levels.WARN)
  return require("dap").ABORT
end

return {
  "mfussenegger/nvim-dap",
  opts = function()
    local dap = require("dap")
    for _, ft in ipairs({ "typescript", "typescriptreact" }) do
      for _, cfg in ipairs(dap.configurations[ft] or {}) do
        if cfg.type == "pwa-node" and cfg.name == "Launch file" then
          cfg.runtimeExecutable = runtime
        elseif cfg.type == "pwa-node" and cfg.name == "Attach" then
          cfg.runtimeExecutable = nil
        end
      end
    end
  end,
}
