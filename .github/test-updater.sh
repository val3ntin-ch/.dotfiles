#!/usr/bin/env bash
# Exercise the updater in an isolated HOME. Never invoke a real package manager.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state"
export XDG_DATA_HOME="$tmp/data" LOG="$tmp/commands" PATH="$tmp/bin:$PATH"
unset NVIM_APPNAME
mkdir -p "$HOME" "$tmp/bin" "$tmp/repo/lib" "$XDG_CONFIG_HOME"/{nvim,fish,yazi}
cp update.sh "$tmp/repo/"
cp lib/install-common.sh "$tmp/repo/lib/"
cat > "$tmp/bin/stub" <<'STUB'
#!/usr/bin/env bash
echo "${0##*/} $* ${DOTFILES_PHASE:-}" >> "$LOG"
if [[ ${0##*/} == brew && $* == "--prefix mermaid-cli" ]]; then echo "$TEST_PREFIX"; fi
[[ "${0##*/}" != "${FAIL_TOOL:-}" && "${DOTFILES_PHASE:-}" != "${FAIL_PHASE:-never}" ]]
STUB
chmod +x "$tmp/bin/stub"
export TEST_PREFIX="$tmp/fake brew"
browser_bin="$TEST_PREFIX/libexec/lib/node_modules/@mermaid-js/mermaid-cli/node_modules/.bin"
mkdir -p "$browser_bin"
ln -s "$tmp/bin/stub" "$browser_bin/puppeteer"
for cmd in brew mmdc claude fnm zsh fish ya nvim; do ln -s stub "$tmp/bin/$cmd"; done
cp "$tmp/bin/stub" "$tmp/repo/doctor.sh"
git init -q "$XDG_CONFIG_HOME"
for dir in nvim fish yazi; do echo original > "$XDG_CONFIG_HOME/$dir/file"; done
git -C "$XDG_CONFIG_HOME" add .
git -C "$XDG_CONFIG_HOME" -c user.name=Tester -c user.email=test@example.org -c commit.gpgsign=false commit -qm base
cd "$tmp/repo"
./update.sh --dry-run > "$tmp/preview"
[[ ! -e "$LOG" && ! -d "$XDG_STATE_HOME" ]]
for bad in '--only' '--only unknown' '--only brew --only node'; do
  # shellcheck disable=SC2086
  if ./update.sh $bad; then exit 1; else [[ $? == 2 ]]; fi
done
./update.sh --only nvim --dry-run > "$tmp/preview"
grep -q 'Neovim mason' "$tmp/preview"
[[ ! -e "$LOG" && ! -d "$XDG_STATE_HOME" ]]
mkdir -p "$XDG_STATE_HOME/dotfiles/updating"
if ./update.sh --only nvim > "$tmp/result" 2>&1; then exit 1; fi
[[ -d "$XDG_STATE_HOME/dotfiles/updating" && ! -e "$LOG" ]]
rmdir "$XDG_STATE_HOME/dotfiles/updating"
mkdir -p "$HOME/v-dev/agents/skills/fixture"
./update.sh --only nvim > "$tmp/result"
[[ ! -e "$HOME/.agents/skills/fixture" ]]
if compgen -G "$XDG_STATE_HOME/dotfiles/backup.*/fish/file" >/dev/null; then exit 1; fi
for tool in 'brew brew' 'claude claude' 'node fnm' 'zsh zsh' 'fish fish' 'yazi ya' 'nvim nvim'; do
  : > "$LOG"
  ./update.sh --only "${tool% *}" > "$tmp/result"
  grep -q "^${tool#* } " "$LOG"
  grep -q '^doctor.sh --check' "$LOG"
  if grep -Ev "^(${tool#* }|doctor.sh) " "$LOG" | grep -v '^puppeteer ' ; then exit 1; fi
  if [[ $tool != 'brew brew' ]] && grep -q '^puppeteer ' "$LOG"; then exit 1; fi
done
: > "$LOG"
./update.sh > "$tmp/result"
grep -q 'brew upgrade --greedy' "$LOG"
grep -q '^puppeteer browsers install chrome-headless-shell ' "$LOG"
grep -q 'ya pkg upgrade' "$LOG"
! grep -q -- '--discard' "$LOG" || exit 1
for phase in lazy treesitter mason; do grep -q "^nvim .* $phase$" "$LOG"; done
grep -q 'doctor.sh --check' "$LOG"
for copy in "$XDG_STATE_HOME"/dotfiles/backup.*/nvim/file; do cmp "$copy" "$XDG_CONFIG_HOME/nvim/file"; done
# Restore the latest usable native version and both personal skill links.
versions="$XDG_DATA_HOME/claude/versions"
launcher="$HOME/.local/bin/claude"
skill="$HOME/v-dev/agents/skills/dual-review"
mkdir -p "$versions" "$skill" "$HOME/.agents/skills"
ln -s "$tmp/removed" "$HOME/.agents/skills/dual-review"
for version in 2.1.9 2.1.10; do cp "$tmp/bin/stub" "$versions/$version"; done
printf '#!/bin/sh\nexit 1\n' > "$versions/2.1.11"
chmod +x "$versions/2.1.11"
rm "$tmp/bin/claude"
export PATH="$tmp/bin:/usr/bin:/bin"
: > "$LOG"
./update.sh --dry-run > "$tmp/preview"
[[ ! -e "$launcher" && ! -s "$LOG" && ! -e "$HOME/.claude/skills/dual-review" ]]
grep -q "claude update" "$tmp/preview"
[[ $(readlink "$HOME/.agents/skills/dual-review") == "$tmp/removed" ]]
./update.sh > "$tmp/result"
[[ $(readlink "$launcher") == "$versions/2.1.10" ]]
grep -q '^claude update' "$LOG"
for client in .claude .agents; do
  [[ $(readlink "$HOME/$client/skills/dual-review") == "$skill" ]]
done
rm "$launcher" "$HOME/.agents/skills/dual-review"
ln -s "$tmp/removed" "$launcher"
mkdir "$HOME/.agents/skills/dual-review"
./update.sh > "$tmp/result"
[[ $(readlink "$launcher") == "$versions/2.1.10" ]]
[[ ! -L "$HOME/.agents/skills/dual-review" && ! -e "$HOME/.agents/skills/dual-review/dual-review" ]]
: > "$LOG"
if FAIL_PHASE=lazy ./update.sh > "$tmp/result" 2>&1; then exit 1; fi
if grep -q ' mason$' "$LOG"; then exit 1; fi
grep -q 'doctor.sh --check' "$LOG"
: > "$LOG"
echo edit >> "$XDG_CONFIG_HOME/yazi/file"
echo edit >> "$XDG_CONFIG_HOME/nvim/file"
git -C "$XDG_CONFIG_HOME" add nvim/file
if FAIL_TOOL=brew ./update.sh > "$tmp/result" 2>&1; then exit 1; fi
if grep -Eq '^(ya|nvim) ' "$LOG"; then exit 1; fi
grep -q 'FAILED: Homebrew' "$tmp/result"
grep -q 'edit' "$XDG_CONFIG_HOME/yazi/file"
grep -q 'edit' "$XDG_CONFIG_HOME/nvim/file"
grep -q 'doctor.sh --check' "$LOG"
echo 'Updater smoke tests passed'
