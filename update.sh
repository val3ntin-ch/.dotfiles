#!/usr/bin/env bash
# macOS maintenance for an existing installation. Compatible with system Bash 3.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd -P)"
config="${XDG_CONFIG_HOME:-$HOME/.config}"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
state="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
dry=false
case "${1:-}" in
  --dry-run) dry=true ;;
  -h|--help) echo "Usage: ./update.sh [--dry-run] (macOS, existing setup)"; exit 0 ;;
  '') ;;
  *) echo "Unknown argument: $1" >&2; exit 2 ;;
esac
[[ $# -le 1 ]] || exit 2
[[ $(uname -s) == Darwin ]] || { echo "Requires macOS and Homebrew." >&2; exit 1; }
cd "$root"
failed=()
run() {
  local label=$1
  shift
  step_ok=true
  printf '\n==> %s\n' "$label"
  if "$dry"; then
    printf ' %q' "$@"
    printf '\n'
  elif ! "$@"; then
    step_ok=false
    failed+=("$label")
    echo "FAILED: $label" >&2
  fi
}

# Check the actual Stow target, even if this script runs from another checkout.
clean_config() {
  local dir="$config/$1" edits
  if [[ ! -d "$dir" ]] || ! edits=$(git -C "$dir" status --porcelain --untracked-files=all -- .) || [[ -n "$edits" ]]; then
    echo "SKIP $dir: missing, unmanaged or edited. Review the files before retrying." >&2
    failed+=("$1 (protected)")
    return 1
  fi
}

if "$dry"; then
  echo "Preview only. No packages or files will be changed."
else
  [[ -z "${NVIM_APPNAME:-}" || $NVIM_APPNAME == nvim ]] || { echo 'Unset NVIM_APPNAME first.' >&2; exit 1; }
  mkdir -p "$state"
  mkdir "$state/updating" || { echo "Update already running? Check $state/updating" >&2; exit 1; }
  trap 'rmdir "$state/updating"' EXIT
  backup=$(mktemp -d "$state/backup.XXXXXXXX")
  echo "Config backup: $backup"
  for dir in nvim fish yazi; do
    if [[ -d "$config/$dir" ]]; then
      mkdir "$backup/$dir"
      cp -Rp "$config/$dir/." "$backup/$dir/"
    fi
  done
fi

# Only fill gaps. Leave real files, directories and live links alone.
repair_link() {
  local target=$1 link=$2
  [[ ! -e "$link" ]] || return 0
  echo "Repair $link -> $target"
  if "$dry"; then return 0; fi
  mkdir -p "${link%/*}" || return 1
  if [[ -L "$link" ]]; then
    ln -sfn "$target" "$link"
  else
    ln -s "$target" "$link"
  fi
}

# Native Claude installs keep versioned binaries even if the launcher disappears.
export PATH="$HOME/.local/bin:$PATH"
planned=false
launcher="$HOME/.local/bin/claude"
if ! command -v claude >/dev/null; then
  versions="$data/claude/versions"
  while IFS= read -r version; do
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || continue
    candidate="$versions/$version"
    [[ -f "$candidate" && -x "$candidate" && -s "$candidate" ]] || continue
    if ! "$dry" && ! "$candidate" --version >/dev/null 2>&1; then continue; fi
    if "$dry" && [[ ! -e "$launcher" ]]; then planned=true; fi
    repair_link "$candidate" "$launcher"
    break
  done < <(for file in "$versions"/*; do basename "$file"; done | sort -t. -k1,1nr -k2,2nr -k3,3nr)
fi

# Mirror the personal skill destinations in ~/v-dev/agents/install.sh.
for skill in "$HOME"/v-dev/agents/skills/*/; do
  [[ -d "$skill" ]] || continue
  skill=${skill%/}
  for client in .claude .agents; do
    repair_link "$skill" "$HOME/$client/skills/${skill##*/}"
  done
done

run "Homebrew metadata" brew update
run "Installed Homebrew formulae and casks" brew upgrade --greedy
if "$planned" || command -v claude >/dev/null; then
  run "Claude Code" claude update
else
  echo "Claude unavailable. Run ./install.sh if still missing after repair." >&2
  if ! "$dry"; then failed+=("Claude Code"); fi
fi
run "Latest Node LTS" fnm install --lts
if "$step_ok"; then
  run "Node tools on latest LTS" fnm exec --using=lts-latest npm install -g --allow-scripts=tree-sitter-cli neovim@latest tree-sitter-cli@latest
fi
export ANTIDOTE_HOME="${ANTIDOTE_HOME:-$data/antidote}"
# Pass the variable to the child shell.
# shellcheck disable=SC2016
run "Zsh plugins" zsh -f -c 'source "$ANTIDOTE_HOME/antidote.zsh" && antidote update'
if clean_config fish; then run "Fish plugins" fish -c 'fisher update'; fi
if clean_config yazi; then run "Yazi packages" ya pkg upgrade; fi

# Start a fresh editor after updating lazy.nvim itself.
if clean_config nvim; then
  export DOTFILES_NVIM_UPDATE="$root/lib/update-nvim.lua"
  for phase in lazy treesitter mason; do
    export DOTFILES_PHASE="$phase"
    run "Neovim $phase" nvim --headless -i NONE '+lua dofile(vim.env.DOTFILES_NVIM_UPDATE)' '+cquit 1'
    if [[ $phase == lazy ]] && ! "$step_ok"; then
      echo 'Skipping remaining Neovim steps after failed plugin update.' >&2
      break
    fi
  done
fi
run "Health checks" "$root/doctor.sh" --check
if (( ${#failed[@]} )); then
  printf '\nIncomplete steps:\n' >&2
  printf '  - %s\n' "${failed[@]}" >&2
  exit 1
fi
if ! "$dry"; then
  echo "Done. Restart Neovim and your shell. Review lockfile changes with git status."
fi
