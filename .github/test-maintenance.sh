#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/fixture" XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/fixture/.config"
export XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data" PATH="$tmp/bin:$PATH"
export DOTFILES="$PWD" NVIM_LOG_FILE="$tmp/nvim.log"
unset GIT_CONFIG_GLOBAL
mkdir -p "$HOME"/{a,b,.config/git,.config/nvim} "$tmp/bin" "$XDG_CACHE_HOME/zsh"
source lib/install-common.sh

# A prior backup and repeated real conflicts must all survive.
echo original > "$HOME/.config/git/ignore"
echo previous > "$HOME/.config/git/ignore.bak"
echo editor > "$HOME/.config/nvim/init.lua"
stow_dotfiles
[[ -L "$HOME/.config/git/ignore" ]]
rm "$HOME/.config/git/ignore"
echo second > "$HOME/.config/git/ignore"
stow_dotfiles
grep -qx previous "$HOME/.config/git/ignore.bak"
grep -qx original "$HOME"/.config/git/ignore.backup.*/ignore
grep -qx second "$HOME"/.config/git/ignore.backup.*/ignore
grep -qx editor "$HOME"/.config/nvim.backup.*/nvim/init.lua
ln -s "$tmp" "$HOME/external"
if backup_conflict "$HOME/external/bin" "$DOTFILES" "$HOME"; then exit 1; fi
[[ -d "$tmp/bin" ]]
private="$HOME/.config/git/config.local"
git config --file "$private" user.email test@example.org
if git_identity_ready; then exit 1; fi
git config --file "$private" user.name 'Your Name'
if git_identity_ready; then exit 1; fi
git config --file "$private" user.name Tester
git_identity_ready
grep -qx 'clipboard-read = ask' .config/ghostty/config
cat > "$tmp/bin/ya" <<'STUB'
#!/bin/sh
echo "$*" > "$HOME/yazi-call"
exit 5
STUB
cat > "$tmp/bin/herdr" <<'STUB'
#!/bin/sh
case "$2" in
  list) echo '{"result":{"panes":[{"focused":true,"pane_id":"p"}]}}' ;;
  process-info) printf '{"result":{"process_info":{"foreground_processes":[{"name":"%s"}]}}}' "$APP" ;;
  *) echo "$*" > "$HOME/pane-call" ;;
esac
STUB
chmod +x "$tmp/bin/"*
for app in nvim zsh; do
  APP=$app sh .config/herdr/nav.sh h
  if [[ $app == nvim ]]; then
    grep -qx 'pane send-keys p ctrl+h' "$HOME/pane-call"
  else
    grep -qx 'pane focus --pane p --direction left' "$HOME/pane-call"
  fi
done
if yazi_plugins; then exit 1; fi
grep -qx 'pkg upgrade' "$HOME/yazi-call"
rm "$HOME/yazi-call"
fish --no-config -c '
  source .config/fish/functions/hdev.fish
  source .config/fish/functions/yaziupdate.fish
  hdev -a "codex; true"
  test $status -eq 2; or exit 1
  yaziupdate
  test $status -eq 5
'
grep -qx 'pkg upgrade' "$HOME/yazi-call"
rm "$HOME/yazi-call"
zsh -f .github/test-dotenv.zsh "$tmp"
grep -qx 'pkg upgrade' "$HOME/yazi-call"
nvim --headless -u NONE -i NONE -n -l .github/test-web-root.lua
echo 'Maintenance checks passed'

# A failed or invalid generator must never replace a good completion.
cat > "$tmp/bin/fixture-completion" <<'STUB'
#!/bin/sh
echo 'export DOT_COMPLETION=broken'
exit 1
STUB
chmod +x "$tmp/bin/fixture-completion"
echo 'export DOT_COMPLETION=good' > "$XDG_CACHE_HOME/zsh/fixture-completion-completion.zsh"
touch -t 200101010101 "$XDG_CACHE_HOME/zsh/fixture-completion-completion.zsh"
sed -n '/^_cache_completion() {/,/^}/p' .config/zsh/conf.d/completions.zsh > "$tmp/cache.zsh"
zsh -fc 'source "$1"; _cache_completion fixture-completion; [[ $DOT_COMPLETION == good ]]' -- "$tmp/cache.zsh"
git check-ignore -q --no-index .env.production
if git check-ignore -q --no-index .env.example; then exit 1; fi
