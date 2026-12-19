-- Resolve from the test path, even when running from a different buffer.
local function project(path)
  local package
  local start = vim.fn.isdirectory(path) == 1 and path or vim.fs.dirname(path)
  local dir = start
  while dir do
    for _, ext in ipairs({ "ts", "js", "cjs", "mjs", "cts", "mts", "json" }) do
      local config = vim.fs.joinpath(dir, "jest.config." .. ext)
      if vim.fn.filereadable(config) == 1 then
        return dir, config
      end
    end
    local manifest = vim.fs.joinpath(dir, "package.json")
    if vim.fn.filereadable(manifest) == 1 then
      package = package or dir
      local ok, data = pcall(vim.json.decode, table.concat(vim.fn.readfile(manifest), "\n"))
      if ok and type(data) == "table" and type(data.jest) == "table" then
        return dir, manifest
      end
    end
    local parent = vim.fs.dirname(dir)
    if parent == dir or vim.uv.fs_stat(dir .. "/.git") then
      break
    end
    dir = parent
  end
  return package or start, nil
end

return {
  "nvim-neotest/neotest",
  dependencies = { "nvim-neotest/neotest-jest" },
  opts = {
    adapters = {
      ["neotest-jest"] = {
        jestConfigFile = function(path)
          local _, config = project(path)
          return config
        end,
        cwd = function(path)
          return (project(path))
        end,
        env = { CI = "true" },
      },
    },
  },
}
