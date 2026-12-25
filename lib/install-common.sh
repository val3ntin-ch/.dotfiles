#!/usr/bin/env bash
# Steps shared by install.sh (macOS) and installLinux.sh — sourced, not run.
# Callers set DOTFILES and `set -euo pipefail` before sourcing.

step() { printf '\n\033[1;36m==> %s\033[0m\n' "$1"; }

# Only fill gaps. Leave real files, directories and live links alone.
repair_link() {
  local target=$1 link=$2
  [[ ! -e "$link" ]] || return 0
  echo "Repair $link -> $target"
  if [[ ${3:-false} == true ]]; then return 0; fi
  mkdir -p "${link%/*}" || return 1
  if [[ -L "$link" ]]; then
    ln -sfn "$target" "$link"
  else
    ln -s "$target" "$link"
  fi
}

repair_personal_skills() {
  local skill client preview=${1:-false}
  # Mirror the personal skill destinations in ~/v-dev/agents/install.sh.
  for skill in "$HOME"/v-dev/agents/skills/*/; do
    [[ -d "$skill" ]] || continue
    skill=${skill%/}
    for client in .claude .agents; do
      repair_link "$skill" "$HOME/$client/skills/${skill##*/}" "$preview" || return 1
    done
  done
}

# Never reuse a previous backup name, even on repeated installs.
backup_conflict() {
  local target=$1 repo=$2 home=$3 resolved dest
  [[ -e "$target" && ! -L "$target" ]] || return 0
  resolved=$(perl -MCwd -e 'print Cwd::abs_path(shift) // die' "$target") || return 1
  [[ "$resolved" != "$repo" && "$resolved" != "$repo"/* ]] || return 0
  [[ "$resolved" == "$home"/* ]] || { echo "Refusing external conflict: $target" >&2; return 1; }
  dest=$(mktemp -d "$target.backup.XXXXXXXX") || return 1
  mv "$target" "$dest/" || return 1
  echo "  conflict backed up: $dest/${target##*/}"
}

stow_dotfiles() {
  step "Stowing dotfiles"
  local repo home f
  repo=$(cd "$DOTFILES" && pwd -P) || return 1
  home=$(cd "$HOME" && pwd -P) || return 1
  [[ -d "$repo/.git" || -f "$repo/.git" ]] || return 1
  backup_conflict "$HOME/.config/nvim" "$repo" "$home" || return 1
  git -C "$repo" ls-files -z -- .config .zshenv | while IFS= read -r -d '' f; do
    case "$f" in *.md) continue ;; esac
    backup_conflict "$HOME/$f" "$repo" "$home" || exit 1
  done || return 1
  # ensure runtime dirs exist before first use
  mkdir -p \
    "$HOME/.local/state/less" \
    "$HOME/.local/state/zsh" \
    "$HOME/.local/share/zsh" \
    "$HOME/.cache/zsh" \
    "$HOME/.config/git" || return 1
  (cd "$DOTFILES" && stow --target="$HOME" --restow .)
}

# set_login_shell <shell-name> [path]  — name "none" skips (CI, containers)
set_login_shell() {
  local name="$1" path="${2:-}" current
  step "Default shell → $name"
  if [[ "$name" == none ]]; then echo "  skipped (LOGIN_SHELL=none)"; return; fi
  [[ -n "$path" ]] || path="$(command -v "$name")"
  grep -qxF "$path" /etc/shells || echo "$path" | sudo tee -a /etc/shells >/dev/null
  if [[ "$(uname -s)" == Darwin ]]; then
    current="$(dscl . -read "$HOME" UserShell | awk '{print $2}')"
  else
    current="$(getent passwd "${USER:-$(id -un)}" | cut -d: -f7)"
  fi
  # chsh always prompts for the password — skip it when already the login shell
  if [[ "$current" != "$path" ]]; then
    chsh -s "$path"
  else
    echo "  already $name"
  fi
}

fish_plugins() (
  step "Fish plugins"
  local bootstrap revision checksum
  bootstrap=$(mktemp) || return 1
  trap 'rm -f "$bootstrap"' EXIT
  revision=a6bf0e5b9e356d57d666bc6def114f16f1e5e209 # Fisher 4.4.5
  checksum=59640d07bda182f2ad0fdfe9dc8a799fb79f46e6e5fc460354ffe2e21f759688
  curl -q -fsS --retry 3 --max-time 45 -o "$bootstrap" \
    "https://raw.githubusercontent.com/jorgebucaran/fisher/$revision/functions/fisher.fish" || return 1
  local actual
  if command -v sha256sum >/dev/null; then
    actual=$(sha256sum < "$bootstrap") || return 1
  else
    actual=$(shasum -a 256 < "$bootstrap") || return 1
  fi
  [[ ${actual%% *} == "$checksum" ]] || { echo "Fisher bootstrap checksum mismatch" >&2; return 1; }
  # The bootstrap is pinned. Individual plugins still follow fish_plugins.
  fish -c 'source "$argv[1]"; and fisher update' "$bootstrap"
)

herdr_integrations() {
  step "Herdr agent integrations"
  # hooks that report each agent's state (working / waiting / done) to herdr's
  # sidebar — idempotent, rewrites to the current version on rerun.
  # Each agent creates its config dir on first launch; create them now so the
  # hooks install on a fresh machine before any agent has run.
  mkdir -p "$HOME/.claude" "$HOME/.codex"
  for agent in claude codex; do
    herdr integration install "$agent"
  done
}

# node_lts [extra global npm packages...]
node_lts() {
  step "Node LTS"
  eval "$(fnm env --shell bash --log-level quiet)"
  fnm install --lts
  # npm blocks package install scripts by default; allow them only for the
  # packages that need one (tree-sitter-cli fetches its binary, pnpm/yarn
  # set up their shims) — never a blanket allow
  npm install -g --allow-scripts=tree-sitter-cli,pnpm,yarn neovim tree-sitter-cli "$@"
}

# Use the Puppeteer shipped with Homebrew's mmdc so the browser revision matches.
mermaid_browser() {
  local prefix cli
  prefix="$(brew --prefix mermaid-cli)" || return 1
  cli="$prefix/libexec/lib/node_modules/@mermaid-js/mermaid-cli/node_modules/.bin/puppeteer"
  if [[ ! -x "$cli" ]]; then
    echo "Missing bundled Puppeteer at $cli. Check the mermaid-cli Homebrew installation." >&2
    return 1
  fi
  "$cli" browsers install chrome-headless-shell
}

yazi_plugins() {
  step "Yazi plugins"
  # `upgrade` (not `install`) so pinned plugin revs in package.toml always sync to
  # whatever yazi version was just installed — a stale pinned rev vs. a newer yazi
  # core is exactly what broke plugin loading last time (yazi's plugin API moved).
  (cd "$HOME/.config/yazi" && ya pkg upgrade)
}

git_identity_ready() {
  local name email
  name=$(git config --global --includes --get user.name) || return 1
  email=$(git config --global --includes --get user.email) || return 1
  [[ "$name" =~ [^[:space:]] && "$name" != 'Your Name' &&
     "$email" =~ ^[^[:space:]@]+@[^[:space:]@]+$ && "$email" != you@example.com ]]
}

next_steps() {
  printf '\n\033[1;32m✓ Done. Open a new terminal — %s is your default shell.\033[0m\n' "${LOGIN_SHELL:-zsh}"
  printf '  Next steps:\n'
  git_identity_ready || echo '    Set user.name and user.email in ~/.config/git/config.local (see README).'
  echo '    Open nvim and run :LazyHealth after plugins install.'
  echo '    Review any changes to Yazi package.toml before committing.'
  gh auth token >/dev/null 2>&1 || echo '    Connect GitHub with gh auth login.'
  echo '    Sign in to claude and codex if needed.'
  echo '    For agent setup run ~/v-dev/agents/install.sh.'
  echo '    Start herdr, then hdev <project> (nvim + agent, -o agent only).'
}

# lazy.nvim warns even when native vim.pack left only empty directories.
cleanup_empty_nvim_pack() {
  # This repo manages only the default profile, never a custom app's tree.
  [[ ${NVIM_APPNAME:-nvim} == nvim ]] || return 0
  local data="${XDG_DATA_HOME:-$HOME/.local/share}/nvim"
  [[ ! -L "$data" ]] || return 0
  local site="$data/site"
  local core="$site/pack/core"
  [[ ! -L "$site" && ! -L "$site/pack" && ! -L "$core" ]] || return 0
  rmdir "$core/opt" 2>/dev/null || true
  rmdir "$core" 2>/dev/null || true
}
