#!/usr/bin/env bash
# All limits are changed in child processes. Never touch the real package tree.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config"
export XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache" TERM=dumb
unset NVIM_APPNAME ZDOTDIR
# shellcheck source=lib/install-common.sh
source lib/install-common.sh
core="$XDG_DATA_HOME/nvim/site/pack/core"
mkdir -p "$core/opt"
touch "$core/opt/.keep"
cleanup_empty_nvim_pack
[[ -f "$core/opt/.keep" ]]
rm "$core/opt/.keep"
cleanup_empty_nvim_pack
[[ ! -e "$core" ]]
mkdir -p "$tmp/other/opt"
ln -s "$tmp/other" "$core"
cleanup_empty_nvim_pack
[[ -L "$core" && -d "$tmp/other/opt" ]]

mv "$XDG_DATA_HOME/nvim" "$tmp/saved"
mkdir -p "$tmp/external/site/pack/core/opt"
ln -s "$tmp/external" "$XDG_DATA_HOME/nvim"
cleanup_empty_nvim_pack
[[ -d "$tmp/external/site/pack/core/opt" ]]
mkdir -p "$XDG_DATA_HOME/custom/site/pack/core/opt"
NVIM_APPNAME=custom cleanup_empty_nvim_pack
[[ -d "$XDG_DATA_HOME/custom/site/pack/core/opt" ]]

check_limit() (
  local soft=$1 hard=$2 expected=$3 result
  ulimit -Sn "$soft"
  ulimit -Hn "$hard"
  result=$(zsh -fi -c 'source .config/zsh/conf.d/limits.zsh; ulimit -Sn; ulimit -Hn')
  [[ "$result" == "$expected"$'\n'"$hard" ]]
  result=$(fish -Ni -c 'source .config/fish/conf.d/limits.fish; ulimit -Sn; ulimit -Hn')
  [[ "$result" == "$expected"$'\n'"$hard" ]]
)
max=$(ulimit -Hn)
if [[ $max == unlimited ]] || (( max >= 16384 )); then
  check_limit 256 16384 8192
  check_limit 12288 16384 12288
fi
if [[ $max == unlimited ]] || (( max >= 1024 )); then
  check_limit 256 1024 1024
fi

# Exercise provider selection even on CI runners without Neovim.
lua - <<'LUA'
local active, fallback, node = "", false, true
vim = { env = { FNM_DIR = "/fnm" }, fn = {
  exepath = function() return active end,
  stdpath = function() return "/config" end,
  executable = function(path)
    if path == "node" then return node and 1 or 0 end
    return (path == "/node-host" or (fallback and path == "/fnm/aliases/lts-latest/bin/neovim-node-host")) and 1 or 0
  end,
} }
local function select_host(override)
  vim.g = { node_host_prog = override }
  dofile(".config/nvim/lua/config/options.lua")
  return vim.g.node_host_prog
end
assert(select_host() == nil)
fallback = true
assert(select_host() == "/fnm/aliases/lts-latest/bin/neovim-node-host")
active = "/node-host"
assert(select_host() == active)
assert(select_host("/custom") == "/custom")
node = false
assert(select_host() == nil)
assert(select_host("/custom") == "/custom")
local image = dofile(".config/nvim/lua/plugins/images.lua")[1].opts.image
assert(image.enabled)
assert(image.resolve("", "assets/logo.png") == nil)
for _, url in ipairs({ "http://example.org/a", "HTTPS://example.org/b" }) do
  assert(image.resolve("", url) == "/config/remote-image.svg")
end
LUA
echo "Neovim environment checks passed"
