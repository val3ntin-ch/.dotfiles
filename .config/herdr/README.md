# Herdr: readable commands

`herdr agent list` answers with one line of JSON. These commands show the same
information as tables, across all your sessions, and take you to a pane or agent.
The native commands are unchanged.

| File | Purpose |
|---|---|
| `config.toml` | Herdr settings and keys |
| `nav.sh` | `Ctrl+h/j/k/l` between herdr panes and nvim splits |
| `cli.sh`, `cli.jq` | Everything on this page: arguments and data, tables |
| `../zsh/conf.d/herdr.zsh`, `../fish/conf.d/herdr.fish` | The command names, one line each |

## Commands

**h** = herdr, then the first letter of what you want to see.

| Short | Full | Shows |
|---|---|---|
| `hs` | `herdr-sessions` | all sessions, running and stopped |
| `hw` | `herdr-workspaces` | workspaces |
| `ht` | `herdr-tabs` | tabs |
| `hp` | `herdr-panes` | panes and the program that runs in each |
| `ha` | `herdr-agents` | agents of one session |
| `haa` | `herdr-agents-all` | agents of every running session |
| `hgo` | `herdr-goto` | a picker: search, Enter, you are there |
| `hlab` | `herdr-lab-agent` | a simulated agent, for practice |
| `hhelp` | `herdr-help` | the cheatsheet |
| none | `herdr-pretty` | native syntax as a table: `herdr-pretty --session work agent list` |

If a short name already means something else in your shell, it keeps its meaning
and only the full name is added. No short name has a conflict today.

```console
$ haa
SESSION  WORKSPACE  TAB     PANE   AGENT             STATUS   DIRECTORY
work     shop api   tests   w1:p2  reviewer (codex)  blocked  ~/code/shop-api
default  dotfiles   1       w3:p1  claude            working  ~/.dotfiles
```

Blocked agents come first, then working, done and idle.

### Which session?

- `ha`, `hw`, `ht`, `hp`: the session of the pane you type in. Outside herdr, the
  default session.
- `ha work`: the session `work`. `ha --session work` is the same.
- `haa`, or `--all` with `hw`, `ht`, `hp` and `ha`: every running session, attached or not.

Listing only reads. It never attaches, never starts a stopped session and never
changes what is focused. Pane ids such as `w1:p1` repeat in every session, so a
pane is identified by session **and** pane id.

### Options

| Option | Where | Effect |
|---|---|---|
| `--blocked` `--working` `--done` `--idle` `--unknown` | `ha`, `haa` | only these states; combine them freely |
| `--session <name>` | `hw` `ht` `hp` `ha` `haa` | one session |
| `--all` | `hw` `ht` `hp` `ha` | every running session |
| `--full` | all lists | nothing shortened, no `~` |
| `--json` | all lists | rows as JSON, for scripts |
| `--help` | everywhere | usage |

- In a terminal, long values are shortened with `…` to fit, and a very
  narrow pane leaves out the directory. In a pipe or file they
  are complete and without colour. `NO_COLOR=1` turns colour off.
- `--json` is a small, stable list of rows. For everything herdr knows, use the
  native command: `herdr --session work agent list`.
- Agent session ids, terminal titles and program arguments are never shown,
  because they can contain prompts or secrets.
- A session that does not answer within 3 seconds is reported and skipped
  (`HERDR_CLI_TIMEOUT=10 haa` waits longer).

| Exit code | Meaning |
|---|---|
| 0 | worked; an empty list is also 0 |
| 1 | failed: unknown or stopped session, herdr error |
| 2 | wrong option or argument |
| 3 | lists: some sessions are shown, others failed (named on stderr). `hgo` prints the same warning, but returns 0 when it takes you there |
| 130 | picker cancelled |

## Agent states

| State | Meaning |
|---|---|
| `blocked` | waits for your answer or approval |
| `working` | busy |
| `done` | finished, and you have not looked at it yet |
| `idle` | finished or waiting, and seen |
| `unknown` | herdr cannot tell |

`done` is never set directly: herdr shows it when an agent goes from working to
idle in a tab you are not looking at. The commands show what the **server** has
seen. Each open herdr window keeps its own Done badges, so a badge can stay after
`ha` already says `idle`, and the other way round.

## Go to a pane or agent

`hgo` lists every pane of every running session. Type to search names,
directories and states; words can be in any order: `hgo work blocked`.

| Key | Action |
|---|---|
| `Ctrl+n` / `Ctrl+p` | next / previous |
| `Alt+j` / `Alt+k` | the same, Vim style. Plain `j`/`k` type text, and herdr uses `Ctrl+j`/`Ctrl+k` to change panes |
| `Enter` | go there |
| `Esc` | cancel, nothing changes |
| `Ctrl+/` | hide or show the details |

What Enter does:

- **Same session:** focuses the pane.
- **Another session, outside herdr:** selects the pane there and attaches.
- **Another session, inside herdr:** selects the pane there and prints the two steps
  to follow: detach with `Ctrl+t` `q`, then `herdr session attach <name>`. Herdr 0.9.5
  has no command to move a client to another session, and it refuses to run inside
  itself. Nothing is detached for you.

Selecting an agent marks it as seen, so `done` becomes `idle`.
Git branches are not searchable here, because herdr's snapshot does not include
them. The native picker (`Ctrl+t` `g`) can search branches.

## Keys

Press `Ctrl+t`, release, then the key. Lowercase and Shift are different keys.

| Key | Action |
|---|---|
| `g` | Go To, this session only. Inside it: `/` search, `b` `w` `i` `d` filter by state, `a` all |
| `w` | Workspace picker |
| `r` | resize mode: `h` `j` `k` `l`, then `Esc` |
| `Shift+r` | reload the config |
| `[` | copy mode |
| `v` | New pane on the right (vertical split) |
| `-` | New pane below (horizontal split) |
| `q` | detach; everything keeps running |

After pulling `main`, press `Ctrl+t`, release, then `Shift+r` in each running
session to load the new keys. Run `hhelp` to see the shortcuts.

## Practice agent

`hlab` shows a simulated agent in the current pane. No AI runs and nothing is paid.

```bash
hlab working mobile-dev
hlab blocked mobile-tests
hlab idle api-dev
```

The agent is named `sim-<name>` and stays until you press `Ctrl+c`. The command
refuses to run in a pane that already has an agent.

**Why it must keep running:** after `herdr pane report-agent …`, the agent vanishes
as soon as the pane is back at the shell prompt. That is herdr's cleanup for agents
that crashed. `hlab` stays in the foreground instead, and tells herdr when it ends.

**To see Done:** run `hlab working demo --then idle --after 10`, go to another tab
within 10 seconds, wait, then run `ha`. Open the tab again and `done` becomes `idle`.

`herdr agent explain` does not work for simulated agents: it explains how herdr
recognised a known agent on screen, and here the state was reported.

## Exercises

Do them once a day for a week, without the mouse and without arrow keys.
Say the letter in your head; the Romanian hint helps it stick.

| # | Do this | Hint |
|---|---|---|
| 1 | `hs`, `hw`, `ht`, `hp`: from the largest thing to the smallest | *sesiuni → spații → taburi → panouri* |
| 2 | Open three tabs; run `hlab` with working, blocked and idle, one in each | *lucrează, blocat, liber* |
| 3 | `ha`, then `ha --blocked`: who waits for you? | *cine mă așteaptă?* |
| 4 | `Ctrl+t` `g`, then `b`, `w`, `i`, `a`, `Esc` | *g = Go To, mergi la* |
| 5 | `hgo`, type `sim blocked`, `Enter` | *go = du-te* |
| 6 | Make a Done agent as shown above and find it with `haa --done` | *gata, dar nevăzut* |
| 7 | `Ctrl+t` `r` and resize, `Esc`; then `Ctrl+t` `Shift+r` to reload | *r mic = redimensionare, R mare = reîncărcare* |
| 8 | `Ctrl+c` in each practice tab; `ha` must be empty again | *curățenie* |

## Troubleshooting

| You see | Do this |
|---|---|
| `command not found: ha` | open a new shell, or `exec zsh` |
| `session 'x' is stopped` | `herdr session attach x` starts it |
| `session 'x': no answer within 3s` | its server hangs. Look at `herdr session list`; `herdr session stop x` ends it **and everything running in it** |
| `this pane already has an agent` | use an empty pane |
| a simulated agent stays after its terminal was killed | it disappears when the pane is back at its prompt |
| anything else | `~/.dotfiles/doctor.sh --check` |

Tests: `.github/test-herdr-cli.sh` (fake herdr) and `.github/test-herdr-live.sh`
(real servers in a temporary home). Both run in `.github/check.sh`.
