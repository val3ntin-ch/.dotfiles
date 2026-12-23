-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua

-- disable providers we don't use (silences :checkhealth warnings)
vim.g.loaded_perl_provider = 0
vim.g.loaded_ruby_provider = 0
vim.g.loaded_python3_provider = 0

-- ensure terminals spawned inside nvim (lazygit, etc.) inherit true color support
vim.env.COLORTERM = "truecolor"

-- FNM installs global packages per Node version. Prefer the active host,
-- then try the LTS alias when the project's Node has no global provider.
if not vim.g.node_host_prog and vim.fn.executable("node") == 1 then
  local host = vim.fn.exepath("neovim-node-host")
  if host == "" then
    local fnm = vim.env.FNM_DIR or (vim.fs.dirname(vim.fn.stdpath("data")) .. "/fnm")
    host = fnm .. "/aliases/lts-latest/bin/neovim-node-host"
  end
  if vim.fn.executable(host) == 1 then
    vim.g.node_host_prog = host
  end
end
