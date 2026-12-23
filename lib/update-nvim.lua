-- Each phase runs in its own headless Neovim. Exit nonzero even on Lua errors.
local phases = {}

function phases.lazy()
  local config = require("lazy.core.config")
  for name, plugin in pairs(config.plugins) do
    if plugin.url and plugin._.installed and vim.uv.fs_stat(plugin.dir .. "/.git") then
      local result = vim.system({ "git", "-C", plugin.dir, "status", "--porcelain", "--untracked-files=no" }):wait()
      assert(result.code == 0 and result.stdout == "", "Check local plugin edits: " .. name)
    end
  end
  require("lazy").update({ wait = true, show = false })
  for name, plugin in pairs(config.plugins) do
    assert(not require("lazy.core.plugin").has_errors(plugin), "Lazy update failed: " .. name)
  end
end

function phases.treesitter()
  assert(require("nvim-treesitter").update(nil, { summary = true }):wait(600000), "Parser update failed")
end

local function await(label, start)
  local finished, success, message = false, false, nil
  start(function(ok, err)
    finished, success, message = true, ok, err
  end)
  assert(vim.wait(600000, function()
    return finished
  end, 100), label .. " timed out")
  assert(success, label .. " failed: " .. tostring(message))
end

function phases.mason()
  local registry = require("mason-registry")
  await("Mason registry", registry.update)
  local failures = {}
  for _, name in ipairs(registry.get_installed_package_names()) do
    local ok, err = pcall(function()
      local pkg = registry.get_package(name)
      local latest = assert(pkg:get_latest_version(), "No registry version")
      if pkg:get_installed_version() ~= latest then
        print("Updating " .. name .. " to " .. latest)
        await(name, function(done)
          pkg:install({ version = latest }, done)
        end)
      end
    end)
    if not ok then
      table.insert(failures, name .. ": " .. tostring(err))
    end
  end
  assert(#failures == 0, table.concat(failures, "\n"))
end

local ok, err = xpcall(phases[vim.env.DOTFILES_PHASE], debug.traceback)
if not ok then
  io.stderr:write(tostring(err), "\n")
  vim.cmd("cquit 1")
else
  vim.cmd("qa!")
end
