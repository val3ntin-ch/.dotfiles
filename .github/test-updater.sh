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
cat > "$tmp/bin/stub" <<'STUB'
#!/usr/bin/env bash
echo "${0##*/} $* ${DOTFILES_PHASE:-}" >> "$LOG"
[[ "${0##*/}" != "${FAIL_TOOL:-}" && "${DOTFILES_PHASE:-}" != "${FAIL_PHASE:-never}" ]]
STUB
chmod +x "$tmp/bin/stub"
for cmd in brew claude fnm zsh fish ya nvim; do ln -s stub "$tmp/bin/$cmd"; done
cp "$tmp/bin/stub" "$tmp/repo/doctor.sh"
git init -q "$XDG_CONFIG_HOME"
for dir in nvim fish yazi; do echo original > "$XDG_CONFIG_HOME/$dir/file"; done
git -C "$XDG_CONFIG_HOME" add .
git -C "$XDG_CONFIG_HOME" -c user.name=Tester -c user.email=test@example.org -c commit.gpgsign=false commit -qm base
cd "$tmp/repo"
./update.sh --dry-run > "$tmp/preview"
[[ ! -e "$LOG" && ! -d "$XDG_STATE_HOME" ]]
./update.sh > "$tmp/result"
grep -q 'brew upgrade --greedy' "$LOG"
grep -q 'ya pkg upgrade' "$LOG"
! grep -q -- '--discard' "$LOG" || exit 1
for phase in lazy treesitter mason; do grep -q "^nvim .* $phase$" "$LOG"; done
grep -q 'doctor.sh --check' "$LOG"
cmp "$XDG_STATE_HOME"/dotfiles/backup.*/nvim/file "$XDG_CONFIG_HOME/nvim/file"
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
