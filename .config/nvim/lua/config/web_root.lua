-- Git alone is insufficient evidence for a workspace-wide language server.
local function configured(dir, server)
  local function exists(name)
    return vim.uv.fs_stat(vim.fs.joinpath(dir, name)) ~= nil
  end
  if server == "graphql" and exists(".graphqlrc") then
    return true
  end
  for _, ext in ipairs({ "js", "ts", "cjs", "mjs", "cts", "mts", "json", "yaml", "yml" }) do
    if server == "graphql" then
      if exists(".graphqlrc." .. ext) or exists("graphql.config." .. ext) or exists(".graphql.config." .. ext) then
        return true
      end
    elseif exists("tailwind.config." .. ext) or exists("theme/static_src/tailwind.config." .. ext) then
      return true
    end
  end
  local path = vim.fs.joinpath(dir, "package.json")
  local stat = vim.uv.fs_stat(path)
  if not stat or stat.type ~= "file" or stat.size > 1024 * 1024 then
    return false
  end
  local ok, pkg = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  end)
  if not ok or type(pkg) ~= "table" then
    return false
  end
  if type(pkg[server]) == "table" then
    return true
  end
  if server == "tailwindcss" then
    for _, group in ipairs({ "dependencies", "devDependencies", "peerDependencies", "optionalDependencies" }) do
      local deps = pkg[group]
      if type(deps) == "table" and (deps.tailwindcss or deps.nativewind or deps["@tailwindcss/postcss"] or deps["@tailwindcss/vite"]) then
        return true
      end
    end
  end
  return false
end

return function(server)
  return function(buf, on_dir)
    local file = vim.api.nvim_buf_get_name(buf)
    if file == "" then
      return
    end
    for dir in vim.fs.parents(file) do
      if configured(dir, server) then
        return on_dir(dir)
      end
      if vim.uv.fs_stat(vim.fs.joinpath(dir, ".git")) then
        return
      end
    end
  end
end
