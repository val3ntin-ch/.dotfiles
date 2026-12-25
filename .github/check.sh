#!/usr/bin/env bash
# Repo health checks — run by CI on every PR, and locally before pushing:
#   .github/check.sh
# Needs: bash zsh fish shellcheck lua(luac) python3>=3.11 (tomllib) stow gitleaks herdr jq neovim
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
FAILED=()
section() { printf '\n\033[1;36m── %s\033[0m\n' "$1"; }
fail() { printf '\033[1;31m✗ %s\033[0m\n' "$1"; FAILED+=("$1"); }
ok() { printf '\033[1;32m✓ %s\033[0m\n' "$1"; }
# tracked files matching a pattern (pipe-safe, no word splitting surprises)
tracked() { git ls-files -z -- "$@"; }

section "Shell scripts: syntax + shellcheck"
while IFS= read -r -d '' f; do
  bash -n "$f" || fail "bash syntax: $f"
done < <(tracked '*.sh')
tracked '*.sh' | xargs -0 shellcheck -S warning || fail "shellcheck"

section "Zsh syntax"
while IFS= read -r -d '' f; do
  zsh -n "$f" || fail "zsh syntax: $f"
done < <(tracked .zshenv '.config/zsh/.zshenv' '.config/zsh/.zprofile' '.config/zsh/.zshrc' '.config/zsh/conf.d/*.zsh')

section "Fish syntax"
while IFS= read -r -d '' f; do
  fish --no-execute "$f" || fail "fish syntax: $f"
done < <(tracked '*.fish')

fish --no-config .github/test-fish.fish || fail "Fish helper regressions"

section "eza aliases accept a path"
# eza's --icons takes an optional value: as the last flag it swallows the path (`ls dir`)
if git grep -nE -- "alias .*eza .*--icons( |'|\"|\$)" -- '*.zsh' '*.fish' '*.zshrc' '*.zshenv' '*.zprofile'; then
  fail "eza alias with bare --icons (use --icons=auto)"
fi

section "Lua syntax"
while IFS= read -r -d '' f; do
  luac -p "$f" || fail "lua syntax: $f"
done < <(tracked '*.lua')

section "TOML / JSON parse"
# tomllib is Python 3.11+; macOS's /usr/bin/python3 is older — use Homebrew's
python3 -c 'import sys; sys.exit(sys.version_info < (3, 11))' \
  || fail "python3 >= 3.11 required (found $(python3 --version 2>&1)) — brew install python"
tracked '*.toml' '*.json' | python3 -c '
import sys, json, tomllib
bad = 0
for f in sys.stdin.read().split("\0"):
    if not f:
        continue
    try:
        with open(f, "rb") as fh:
            tomllib.load(fh) if f.endswith(".toml") else json.load(fh)
    except Exception as e:
        print(f"{f}: {e}"); bad = 1
sys.exit(bad)
' || fail "toml/json parse"

section "No machine-specific home paths"
# configs must use ~ / $HOME — a hardcoded /Users/<name> breaks every other machine.
# Any account-name characters, with or without a trailing path or quotes.
if git grep -nIE '/(Users|home)/[A-Za-z0-9._-]+' -- ':!.github/check.sh'; then
  fail "hardcoded home path"
fi

section "Secrets (gitleaks)"
gitleaks dir . --no-banner --redact || fail "gitleaks: working tree"
# full history: a secret committed and later deleted is still public
gitleaks git . --no-banner --redact || fail "gitleaks: git history"

section "Herdr config"
TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT
mkdir -p "$TMP_HOME/.config/herdr"
cp .config/herdr/config.toml "$TMP_HOME/.config/herdr/"
HOME="$TMP_HOME" XDG_CONFIG_HOME="$TMP_HOME/.config" herdr config check || fail "herdr config check"
rm -rf "$TMP_HOME/.config/herdr"

section "Maintenance and identity boundaries"
if git config --file .config/git/config --no-includes --get-regexp '^user\.(name|email)$' >/dev/null; then
  fail "Keep personal Git identity in config.local"
else
  [[ $? == 1 ]] || fail "Invalid Git config"
fi
if git ls-files --error-unmatch .config/git/config.local >/dev/null 2>&1; then
  fail "Private Git configuration tracked"
fi
.github/test-maintenance.sh || fail "Maintenance regressions"

section "Neovim environment"
.github/test-neovim-health.sh || fail "Neovim environment"

section "Herdr commands (fake herdr, then real servers in a temporary home)"
.github/test-herdr-cli.sh > "$TMP_HOME/herdr-cli.log" 2>&1 & cli_tests=$!
.github/test-herdr-live.sh > "$TMP_HOME/herdr-live.log" 2>&1 & live_tests=$!
wait "$cli_tests" || { cat "$TMP_HOME/herdr-cli.log"; fail "Herdr commands"; }
wait "$live_tests" || { cat "$TMP_HOME/herdr-live.log"; fail "Herdr commands on real servers"; }
tail -qn1 "$TMP_HOME/herdr-cli.log" "$TMP_HOME/herdr-live.log"

section "Updater (mock package managers)"
.github/test-updater.sh || fail "update.sh"

section "Stow into a fresh HOME"
if stow --target="$TMP_HOME" --restow . 2>&1; then
  for p in lib doctor.sh update.sh install.sh installLinux.sh .github README.md; do
    [[ -e "$TMP_HOME/$p" ]] && fail "stow leaked repo-only path into HOME: $p"
  done
  [[ -L "$TMP_HOME/.zshenv" ]] || fail "stow did not link ~/.zshenv"
else
  fail "stow"
fi

section "Fresh login shells load env"
# catches env files that exist but never get sourced (e.g. $ZDOTDIR/.zshenv)
for sh in zsh fish; do
  out="$(env -i HOME="$TMP_HOME" PATH=/usr/bin:/bin TERM=dumb "$(command -v "$sh")" -l -c 'echo "$EDITOR|$DO_NOT_TRACK"' 2>/dev/null | tail -1)"
  [[ "$out" == "nvim|1" ]] && ok "$sh login env" || fail "$sh login env (got '$out', want 'nvim|1')"
done
command -v fish >/dev/null && env -i HOME="$TMP_HOME" PATH=/usr/bin:/bin TERM=dumb "$(command -v fish)" -c 'functions -q hdev' \
  || fail "fish: hdev function not found"
# through the stowed links, as on a fresh machine
env -i HOME="$TMP_HOME" PATH="$PATH" zsh -fc 'source "$HOME/.config/zsh/conf.d/herdr.zsh" && herdr-help' >/dev/null \
  || fail "zsh: herdr commands not found"

printf '\n'
if ((${#FAILED[@]})); then
  printf '\033[1;31m%d check(s) failed:\033[0m\n' "${#FAILED[@]}"
  printf '  - %s\n' "${FAILED[@]}"
  exit 1
fi
printf '\033[1;32mAll checks passed.\033[0m\n'
