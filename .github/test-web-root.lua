local temp = vim.fn.tempname()
local root = temp
local function test()
  vim.fn.mkdir(root .. "/app/src", "p")
  vim.fn.mkdir(root .. "/.git")
  vim.api.nvim_buf_set_name(0, root .. "/app/src/test.tsx")
  root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.api.nvim_buf_get_name(0))))
  vim.opt.runtimepath:prepend(".config/nvim")
  package.loaded["config.lazy"] = true
  dofile(".config/nvim/init.lua")
  if vim.fn.has("nvim-0.13") == 1 then
    assert(type(vim.lsp.inlay_hint.get) == "function")
  end
  local servers
  for _, spec in ipairs(dofile(".config/nvim/lua/plugins/webdev.lua")) do
    if spec[1] == "neovim/nvim-lspconfig" then
      servers = spec.opts.servers
    end
  end
  local function check(server, expected)
    local calls = 0
    assert(servers[server].workspace_required)
    servers[server].root_dir(0, function(path)
      calls = calls + 1
      assert(path == expected)
    end)
    assert(calls == (expected and 1 or 0), server)
  end
  vim.fn.writefile({ "{" }, root .. "/app/package.json")
  check("graphql")
  check("tailwindcss")
  vim.fn.writefile({ '{"devDependencies":{"tailwindcss":"4"}}' }, root .. "/package.json")
  check("tailwindcss", root)
  check("graphql")
  vim.fn.mkdir(root .. "/app/.git")
  check("tailwindcss")
  vim.fn.writefile({}, root .. "/app/.graphqlrc.yml")
  check("graphql", root .. "/app")
  vim.fn.writefile({}, root .. "/app/tailwind.config.ts")
  check("tailwindcss", root .. "/app")
end
local ok, err = pcall(test)
vim.fn.delete(temp, "rf")
assert(ok, err)
print("Web root checks passed")
