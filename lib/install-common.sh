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

stow_dotfiles() {
  step "Stowing dotfiles"
  # back up any real dirs that would conflict with stow symlinks
  [[ -d "$HOME/.config/nvim" && ! -L "$HOME/.config/nvim" ]] && mv "$HOME/.config/nvim" "$HOME/.config/nvim.bak"
  # back up any real files where stow needs a symlink (e.g. app-created
  # ~/.config/git/ignore or ~/.config/lazygit/config.yml) — otherwise stow
  # aborts the whole run with a conflict
  (cd "$DOTFILES" && git ls-files -- .config .zshenv) | while IFS= read -r f; do
    target="$HOME/$f"
    # skip if missing, a symlink, or already resolving into the repo
    # (folded stow dirs make repo files look like real files at $HOME)
    [[ -e "$target" && ! -L "$target" ]] || continue
    # perl, not realpath(1): macOS only ships realpath since 13
    [[ "$(perl -MCwd -e 'print Cwd::abs_path(shift)' "$target")" == "$DOTFILES"/* ]] && continue
    mv "$target" "$target.bak"
    echo "  conflict backed up: $target → $target.bak"
  done
  # ensure runtime dirs exist before first use
  mkdir -p \
    "$HOME/.local/state/less" \
    "$HOME/.local/state/zsh" \
    "$HOME/.local/share/zsh" \
    "$HOME/.cache/zsh" \
    "$HOME/.config/git"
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

fish_plugins() {
  step "Fish plugins"
  fish -c "
    curl -sL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish | source
    fisher update
  "
}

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
  eval "$(fnm env --log-level quiet)"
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
  # --discard: plugins/ is pure upstream cache, never hand-edited — any local diff
  # (partial upgrade, prior manual `rm -rf` fix) should never block this from running.
  (cd "$HOME/.config/yazi" && ya pkg upgrade --discard)
}

next_steps() {
  printf '\n\033[1;32m✓ Done. Open a new terminal — %s is your default shell.\033[0m\n' "${LOGIN_SHELL:-zsh}"
  printf '  Next steps:\n'
  printf '    1. Set git identity (once per machine):\n'
  printf '       cat > ~/.config/git/config.local <<EOF\n'
  printf '       [user]\n'
  printf '           name  = Your Name\n'
  printf '           email = you@example.com\n'
  printf '       EOF\n'
  printf '    2. nvim                  → first launch installs all plugins (~2-5 min)\n'
  printf '    3. :LazyHealth           → verify everything is working\n'
  printf '    4. If `ya pkg upgrade` above changed package.toml, commit it —\n'
  printf '       keeps other machines in sync with the plugin revs that just worked.\n'
  printf '    5. Log in once: gh auth login · claude · codex\n'
  printf '    6. Agent setup (private repo): ~/v-dev/agents/install.sh\n'
  printf '    7. herdr                 → then `hdev <project>` (nvim + agent; -o agent only)\n\n'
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
