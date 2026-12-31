# .dotfiles

Personal terminal setup for macOS and Linux — one script from zero to fully configured shell.

## Table of contents

- [Install](#install)
- [What install.sh does](#what-installsh-does)
- [Linux](#linux)
- [Structure](#structure)
- [Installed tools](#installed-tools)
- [Day-to-day](#day-to-day)

---

## Install

> macOS: `install.sh`. Linux: `installLinux.sh` (see [Linux](#linux)).
> Requires an internet connection.

```bash
# 1. clone the repo into ~/.dotfiles
git clone https://github.com/val3ntin-ch/.dotfiles ~/.dotfiles

# 2. run the bootstrap — installs all tools, stows dotfiles, sets zsh as default shell
~/.dotfiles/install.sh
```

Open a new terminal when done. Zsh is the default shell; fish is fully configured too.

> **Machine-specific config** (API keys, SDK paths, local tools) goes in
> `~/.config/fish/config-local.fish` (fish) or `~/.config/zsh/.zshrc.local`
> (zsh) — created manually per machine, gitignored, never committed.

---

## What install.sh does

| Step | Action |
|---|---|
| 0 | Install or update Xcode CLI tools via `softwareupdate` (C compiler for nvim-treesitter; Homebrew needs them current); accepts the Xcode license if full Xcode is installed |
| 1 | Install Homebrew (skip if already installed) |
| 2 | Install all CLI tools via `brew install` |
| 3 | Install Yazi + preview dependencies via `brew install` |
| 4 | Install herdr, Claude Code, Codex, Conductor (and remove OpenCode if present); remove stale non-brew copies in `~/.local/bin` |
| 5 | Install Ghostty + Nerd Fonts via `brew install --cask` |
| 6 | Stow dotfiles to `$HOME` via GNU Stow + create runtime dirs. Pre-existing real files that would conflict (e.g. app-created `~/.config/git/ignore`) are backed up as `*.backup.XXXXXXXX/` automatically |
| 7 | Set zsh as default shell via `chsh` (`LOGIN_SHELL=fish ./install.sh` for fish; skipped if already set) |
| 8 | Install fish plugins via Fisher |
| 9 | Install herdr agent-state hooks for claude, codex |
| 10 | Install Node LTS via fnm + global npm packages (neovim, tree-sitter-cli) |
| 11 | Install/upgrade Yazi plugins (`ya pkg upgrade`) |

Rerunning is safe: most installed brew packages are left as they are, but
neovim and codex are upgraded on purpose, and fish plugins, yazi plugins, npm
globals and the Xcode CLI tools are updated when newer versions exist. `chsh`
and the Xcode license only prompt when something changes. Agent plugins, skills, rules
and agent configs are in a separate private repo; clone it to `~/v-dev/agents` and run
its `install.sh`.

**After install — one-time per machine:**

```bash
# Only if missing. Replace both examples with your own details.
git config --file ~/.config/git/config.local user.name "Your Name"
git config --file ~/.config/git/config.local user.email "you@example.com"

# open nvim — plugins install automatically (~2-5 min first launch)
nvim
```

---

## Linux

```bash
git clone https://github.com/val3ntin-ch/.dotfiles ~/.dotfiles
~/.dotfiles/installLinux.sh
```

Works on any distro family with **apt** (Debian, Ubuntu, Mint, Pop!_OS),
**dnf** (Fedora, RHEL, Alma, Rocky), or **pacman** (Arch, Manjaro, EndeavourOS), on x86_64 and aarch64. CI installs it on Ubuntu
24.04, Fedora and Arch on every PR.

How it gets each tool:

1. **Native packages first** (apt/dnf/pacman) — names are mapped per
   distro. On Arch, the installer includes the separate
   [libatomic package](https://archlinux.org/packages/core/x86_64/libatomic/files/)
   so Node LTS can load `libatomic.so.1`. The installer skips unavailable package names.
2. **Upstream fallback** for anything missing or too old, into `~/.local/bin`:
   GitHub releases (lazygit, eza, delta, vivid, ouch, yazi, gh, zoxide, fzf,
   resvg), neovim's release tarball when the distro's nvim is older than
   0.11.2, fzf when older than 0.48 (`fzf --fish`), and the official installers
   for starship, fnm, herdr and Claude Code. pyenv/rbenv are cloned.
3. **npm (via fnm's Node LTS):** codex, pnpm, yarn, markdownlint-cli2,
   neovim, tree-sitter-cli.
4. **Desktop only** (auto-detected, or `DESKTOP=1`/`0`): Ghostty from the
   official repos where it exists (Arch; elsewhere a link to
   ghostty.org's install docs) and JetBrains Mono + Symbols Nerd Fonts into
   `~/.local/share/fonts`.
5. **Same shared steps as macOS** (`lib/install-common.sh`): stow, login
   shell (`LOGIN_SHELL=zsh|fish|none`, default zsh), fish plugins, herdr agent hooks, yazi
   plugins.

**Sources — official and public only:**

| Kind | Where from |
|---|---|
| Distro packages | the distro's own official repos (no PPAs, COPRs, AUR or snaps) |
| GitHub releases | the project's own upstream repo, **sha256-verified** against the digest GitHub publishes for each asset (mismatch or no published digest = refused): junegunn/fzf, jesseduffield/lazygit, eza-community/eza, dandavison/delta, sharkdp/vivid, ouch-org/ouch, sxyazi/yazi, cli/cli, ajeetdsouza/zoxide, linebender/resvg, neovim/neovim, ryanoasis/nerd-fonts |
| Official install scripts | starship.rs, fnm.vercel.app, herdr.dev, claude.ai (HTTPS, each project's documented installer) |
| Git clones | pyenv/pyenv, rbenv/rbenv, rbenv/ruby-build |
| npm registry | @openai/codex, pnpm, yarn, markdownlint-cli2, neovim, tree-sitter-cli |

Ghostty is installed only where an official distro repo has it (Arch);
elsewhere the script points to ghostty.org's install docs.

Not on Linux: Conductor (macOS app), Homebrew. Debian/Ubuntu's `batcat` and
`fdfind` are linked as `bat` and `fd`.

---

## Structure

```
~/.dotfiles/
├── install.sh              macOS bootstrap script
├── installLinux.sh         Linux bootstrap (apt/dnf/pacman)
├── doctor.sh               repair + health check, any machine
├── lib/install-common.sh   steps shared by both installers (not stowed)
├── .github/                CI workflow + check.sh (not stowed)
├── .zshenv                 sets ZDOTDIR=~/.config/zsh, sources it (only file at $HOME)
└── .config/
    ├── fish/               Fish shell — conf.d, functions, abbreviations
    ├── git/                Git — shared config + delta diff + global ignore
    ├── zsh/                Zsh — antidote plugins, aliases, completions
    ├── nvim/               Neovim — LazyVim + React/TS/Tailwind/ESLint/Prettier
    ├── herdr/              Herdr — agent multiplexer (replaces tmux)
    ├── lazygit/            Lazygit — Catppuccin Mocha theme + delta pager
    ├── ghostty/            Ghostty terminal config
    ├── starship/           Starship prompt (shared by fish + zsh)
    └── yazi/               Yazi file manager + previews
```

---

## Installed tools

### Terminal & shells

| Tool | Purpose |
|---|---|
| [Ghostty](https://ghostty.org) | Terminal emulator |
| [zsh](https://zsh.sourceforge.io) | Default login shell |
| [fish](https://fishshell.com) | Fully configured alternative (`LOGIN_SHELL=fish ./install.sh`) |
| [starship](https://starship.rs) | Prompt — shared by fish and zsh |

### Core CLI

| Tool | Purpose |
|---|---|
| [neovim](https://neovim.io) | Editor |
| [herdr](https://herdr.dev) | Terminal multiplexer for AI agents |
| [yazi](https://yazi-rs.github.io) | File manager with image preview |
| [git](https://git-scm.com) | Version control |
| [gh](https://cli.github.com) | GitHub CLI |
| [lazygit](https://github.com/jesseduffield/lazygit) | Git TUI |
| [git-delta](https://dandavison.github.io/delta) | Diff pager |
| [fzf](https://github.com/junegunn/fzf) | Fuzzy finder |
| [zoxide](https://github.com/ajeetdsouza/zoxide) | Smart `cd` with frecency |
| [eza](https://eza.rocks) | Modern `ls` |
| [bat](https://github.com/sharkdp/bat) | Modern `cat` with syntax highlighting |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | Fast `grep` |
| [fd](https://github.com/sharkdp/fd) | Fast `find` |
| [vivid](https://github.com/sharkdp/vivid) | `LS_COLORS` theme generator |
| [ouch](https://github.com/ouch-org/ouch) | Compress and decompress archives |
| [jq](https://jqlang.github.io/jq) | JSON processor |
| [watchman](https://facebook.github.io/watchman) | File watcher (React Native) |
| [markdownlint-cli2](https://github.com/DavidAnson/markdownlint-cli2) | Markdown linter |

### Yazi preview dependencies

| Tool | Enables |
|---|---|
| ffmpeg-full | Video thumbnails |
| imagemagick-full | Image preview |
| poppler | PDF preview |
| resvg | SVG preview |
| sevenzip | Archive contents |

### Language runtimes & managers

| Tool | Purpose |
|---|---|
| [node](https://nodejs.org) | System Node (for Mason/tooling) |
| [fnm](https://github.com/Schniz/fnm) | Node version manager (installs LTS on setup) |
| [pnpm](https://pnpm.io) / [yarn](https://yarnpkg.com) | Node package managers |
| [go](https://go.dev) | Go toolchain |
| [pyenv](https://github.com/pyenv/pyenv) | Python version manager |
| [rbenv](https://github.com/rbenv/rbenv) | Ruby version manager |

### Neovim — via [LazyVim](https://lazyvim.org) + [Mason](https://github.com/mason-org/mason.nvim)

Open Mason with `:Mason` or `Space c m`. Snacks shows local images inline and substitutes a local placeholder for HTTP(S) image links in documents. Neo-tree remains the file explorer.
Interactive Zsh and Fish raise low file limits toward 8192 without changing the hard limit.
Neovim looks for `neovim-node-host` on PATH, then under FNM’s LTS alias.
Use `./doctor.sh` to remove empty native package directories. Populated directories are preserved.

| Layer | Tool | Purpose |
|---|---|---|
| LSP | vtsls | TypeScript / JavaScript |
| LSP | eslint-lsp | ESLint linting |
| LSP | tailwindcss-ls | Tailwind class completions |
| LSP | cssls | CSS / SCSS |
| LSP | html | HTML |
| LSP | emmet_ls | Emmet snippets |
| LSP | graphql-ls | GraphQL |
| LSP | jsonls | JSON + schema validation |
| LSP | yamlls | YAML (Docker Compose, CI configs) |
| LSP | dockerls | Dockerfile |
| LSP | marksman | Markdown |
| Formatter | prettierd | JS/TS/CSS/HTML/JSON/YAML/Markdown/GraphQL |
| Formatter | stylua | Lua |
| Formatter | shfmt | Shell |
| Debug | nvim-dap + js-debug-adapter | Node / Chrome debugging |
| Tests | neotest + neotest-jest | Run Jest tests inline |
| Theme | Catppuccin Mocha | OneDark Deep fallback; ghostty/herdr/yazi/fzf use Catppuccin |

### Fish plugins — via [Fisher](https://github.com/jorgebucaran/fisher)

| Plugin | Purpose |
|---|---|
| [jorgebucaran/fisher](https://github.com/jorgebucaran/fisher) | Plugin manager |
| [kidonng/zoxide.fish](https://github.com/kidonng/zoxide.fish) | Zoxide integration |
| [patrickf1/fzf.fish](https://github.com/PatrickF1/fzf.fish) | fzf key bindings |
| [jhillyerd/plugin-git](https://github.com/jhillyerd/plugin-git) | Git abbreviations |
| [catppuccin/fish](https://github.com/catppuccin/fish) | Catppuccin Mocha theme |

### Zsh plugins — via [antidote](https://getantidote.github.io)

| Plugin | Purpose |
|---|---|
| zsh-users/zsh-completions | Completion definitions for 100+ tools |
| zdharma-continuum/fast-syntax-highlighting | As-you-type syntax coloring |
| zsh-users/zsh-autosuggestions | Fish-style ghost text from history |
| zsh-users/zsh-history-substring-search | `↑/↓` searches history by substring |
| Aloxaf/fzf-tab | Replaces completion menu with fzf |
| jeffreytse/zsh-vi-mode | Full vi keybindings + text objects |
| hlissner/zsh-autopair | Auto-close brackets and quotes |
| kutsan/zsh-system-clipboard | Vi-mode yank/paste ↔ system clipboard |
| mollifier/cd-gitroot | `cdg` — jump to git repo root |

Native (no plugin needed):
- **dotenv** — review the file first. `dotenv` loads once, `dotenv allow` approves this directory and exact content, `dotenv deny` unloads and silences that version. Legacy approvals are ignored. Use uppercase `KEY=value`, optional `export`, outer quotes and full-line comments. No shell expansion, multiline syntax or symlinked files. Values are restored on the next directory change in this shell. Children inherit exports. Only approve trusted settings because programs can act on environment variables.
- **magic-enter** — empty `Enter` → `eza -la` or `git status`
- **colored man pages** — via `MANPAGER=bat`

### AI agents

| Tool | Purpose |
|---|---|
| [Claude Code](https://claude.com/claude-code) | Anthropic coding agent (native installer, auto-updates) |
| [Codex](https://github.com/openai/codex) | OpenAI coding agent (cask) |
| [Conductor](https://conductor.build) | Mac app — parallel Claude/Codex agents in worktrees |

Each CLI agent gets herdr's integration hook (`herdr integration install …`),
so the herdr sidebar shows whether an agent is working, waiting or done.

### Fonts

| Font | Purpose |
|---|---|
| JetBrains Mono Nerd Font | Primary monospace font |
| Symbols Only Nerd Font | Nerd Font icon fallback |

---

## Day-to-day

**Update a machine to the latest dotfiles:**

```bash
cd ~/.dotfiles && git pull
exec zsh          # or: exec fish — restart shell to pick up changes
```

Configs are symlinks, so `git pull` updates them in place — no re-stow needed
unless files were added/moved. In Herdr, press `Ctrl+t` then `Shift+r` to reload the config.

**Upgrade the existing macOS development environment:**

Close editors and save work first. Run from this checkout:

```bash
./update.sh --only nvim --dry-run  # brew, claude, node, zsh, fish, yazi or nvim
./update.sh --dry-run   # print the plan and inspect config status
./update.sh             # run upgrades, then doctor.sh --check
git status --short      # review lockfile changes before committing
```

A targeted run still checks overall health. Only the Claude step repairs
Claude and personal skill links. Without a selector this updates **all installed Homebrew formulae and casks** (including
self-updating apps via `--greedy`, subject to Homebrew pins), native Claude
Code if installed, the latest fnm Node LTS and its global Neovim provider
and tree-sitter CLI, Antidote, Fisher, Yazi packages, lazy.nvim plugins,
Tree-sitter parsers and installed Mason packages. Neovim updates use the
versions allowed by your plugin configuration and Mason registry.
Restart your shell and editor afterwards. Existing project Node selections,
app dependencies, macOS, Xcode and Git branches are outside this command.

Before upgrading, the script copies the selected Fish, Yazi and Neovim configs
to a private directory under `$XDG_STATE_HOME/dotfiles` (defaults to
`~/.local/state/dotfiles`). This is a config backup, not a package rollback.
If a config directory has Git edits, review and commit or save them before
retrying that step. The script never runs Yazi with `--discard`.
A skipped or failed step produces a nonzero exit and a summary. If a
forced shutdown leaves an `updating` directory, check no other updater
is running before removing the empty directory with `rmdir`.

**Something not working (hdev, shells, a tool)? Run the doctor:**

```bash
~/.dotfiles/doctor.sh           # repair, then check
~/.dotfiles/doctor.sh --check   # check only, changes nothing
```

Repairs (safe to repeat): pull the latest dotfiles (fast-forward only), remove
stale non-Homebrew copies of herdr/gh that shadow Homebrew's (macOS), re-stow,
clear zsh completion/antidote caches, sync fish plugins, restore nvim plugins
to `lazy-lock.json`, sync yazi plugins, reinstall herdr agent hooks and reload
the herdr config. Then it checks every tool, that herdr supports what `hdev`
uses, fresh login shells, `hdev` in fish and zsh, git identity and `gh` auth —
every ✗ comes with its fix. Afterwards restart open shells: `exec $SHELL`.

### Yazi recovery

If `ya pkg install` reports modified contents, a hash mismatch or a missing `main.lua`,
move only the damaged plugin out of the installation directory. For example,
if the error names `git.yazi`, run the following (substitute the actual plugin
name). A network error alone does not call for moving any files.

```bash
cd ~/.config/yazi &&
backup=$(mktemp -d) &&
mv plugins/git.yazi "$backup/" &&
printf 'Backup saved in %s\n' "$backup" &&
ya pkg install
```

This restores the revision pinned in `package.toml` without discarding local
edits. Compare the backup with the restored plugin before removing it.

### Mermaid rendering on macOS

The installer and updater use Homebrew's Mermaid CLI and its bundled Puppeteer
to install the matching Chrome Headless Shell in the user browser cache.
The first run and browser revision changes require a download. To check rendering:

```bash
printf 'graph TD\n  A --> B\n' | mmdc -i - -o "$(mktemp -d)/diagram.svg"
```

Tailwind and GraphQL start only for projects with matching configuration or
package metadata. A Git root stops the search. For shared setups, declare
Tailwind in the workspace manifest or add a GraphQL configuration file.

**Re-stow after adding or moving dotfiles:**

```bash
cd ~/.dotfiles && stow --target="$HOME" --restow .
```

**Stow conflicts** — inspect the conflicting path before moving anything.
The installer and doctor log each private backup directory next to its original.
To roll back, inspect the backup and destination, move only the newly created
link aside, then move the saved file back. Avoid adopting secrets into the repo.

**Machine-local config** — create once per machine, never committed:

```bash
# API tokens, SDK paths, local tool config
~/.config/fish/config-local.fish
~/.config/zsh/.zshrc.local

# git identity
~/.config/git/config.local
```

---

## Herdr + Neovim workflow

Plain `herdr` reopens the default persistent session. In a separate Ghostty
tab outside Herdr, use `herdr --session learning` to create or reopen an
independent session. `herdr session list` lists sessions. For another project
in the current session, use `hdev -n <directory>` and switch with `Ctrl+t w`.

Prefix is `Ctrl+t` (same as the old tmux setup).

| Keys | Action |
|---|---|
| `hdev [-o] [-n] [-a codex] [dir\|zoxide-query]` | Open nvim (left 70%) + an agent (right 30%, default claude) for a project. What already runs is focused, not duplicated. Free panes are used first — the pane you typed `hdev` in (when it's the project's workspace), then idle shell panes — and a pane is split only when none is free. Inside a git repo it uses the repo root. Always prints what it did; herdr errors point to `doctor.sh`. `-o` agent only, `-n` forces a new workspace |
| `hs` `hw` `ht` `hp` `ha` | Sessions, workspaces, tabs, panes, agents as tables. `haa` shows the agents of every session |
| `hgo` | Search all panes and agents, Enter goes there |
| `hhelp` | All herdr commands and keys. Details: [.config/herdr/README.md](.config/herdr/README.md) |
| `Ctrl+h/j/k/l` in nvim | Move between nvim splits, then into the neighbouring herdr pane |
| `prefix h/j/k/l` | Move between herdr panes (from a shell/agent pane) |
| `prefix v` | Open a pane on the right |
| `prefix -` | Open a pane below |
| `prefix w` | Workspace picker |
| `prefix shift+g` | New git worktree workspace — run a second agent on its own branch |
| `prefix alt+g` / `prefix y` | lazygit / yazi popup |
| `prefix g` | Go To |
| `prefix r` | Enter resize mode. Press `h` (left), `j` (down), `k` (up) or `l` (right) repeatedly without the prefix. Press `Esc` to exit. |
| `prefix Shift+r` | Reload config |
| `prefix ?` | All keys |

**Sessions persist.** Detach with `prefix q`. The server keeps the terminals
open. Run `herdr` for `default` or `herdr session attach learning` for `learning`.
After a reboot or server restart Herdr restores every workspace, tab and pane and
resumes each agent into its conversation (`[session] resume_agents_on_restore`).
An agent that never got a message has nothing to resume (Claude prints `No
conversation found`) and nvim isn't restored — those panes come back as plain
shells. Run `hdev` again: it focuses what's still running and
reuses those idle panes instead of adding new ones.

Agents running in herdr can drive it too: `herdr --skill` prints the skill
file that teaches an agent to open panes and start other agents.

---

## Privacy / telemetry

Opt-outs set by this repo. Auto-updates stay on for Claude Code.

| Where | What |
|---|---|
| `.config/zsh/.zshenv`, `.config/fish/conf.d/env.fish` | `DO_NOT_TRACK`, Claude Code `DISABLE_TELEMETRY` + `DISABLE_ERROR_REPORTING`, Vercel plugin, Caveman plugin, Next.js, Turborepo, Expo, Astro, Gatsby, Storybook, Homebrew analytics |
| `.config/herdr/config.toml` `[update]` | No background version/manifest checks to herdr.dev — update with `brew upgrade herdr` |

Your prompts and code still go to the model provider; these switches only cut
the extra usage tracking.

---

## Migrating an existing machine from tmux

```bash
cd ~/.dotfiles && git pull
./install.sh                         # installs herdr/agents, restows, removes tmux symlinks
brew uninstall tmux sesh             # optional, no longer used
fish -c 'fisher update'              # drops tmux.fish
nvim --headless "+Lazy! clean" +qa   # drops vim-tmux-navigator
```
