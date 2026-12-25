#!/usr/bin/env bash
# Readable tables, a picker and a practice agent on top of the native herdr CLI.
# The shell commands (hs, ha, hgo, …) are thin wrappers around this script:
# zsh/conf.d/herdr.zsh and fish/conf.d/herdr.fish. Reference: README.md here.
#
# Listing only reads: one `herdr --session <name> api snapshot` per session, each
# with a time limit, because a dead server's socket would block herdr forever.
# Exit codes: 0 ok · 1 failed · 2 wrong usage · 3 some sessions failed · 130 cancelled
# Runs on macOS's bash 3.2: no associative arrays, no bare "${empty[@]}" under set -u.
set -uo pipefail

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
TIMEOUT="${HERDR_CLI_TIMEOUT:-3}"
LAB_SOURCE=herdr-lab
ME=herdr-help
TMP=
# checked once here: tables pass through a file before they reach the terminal
TTY=false
[[ -t 1 ]] && TTY=true

warn() { printf '%s: %s\n' "$ME" "$1" >&2; }
die() { warn "$1"; exit "${2:-1}"; }
need() { command -v "$1" >/dev/null 2>&1 || die "$1 not found. $2"; }
# macOS before 27 has no `timeout`; perl ships with it and with every git install
limit() { perl -e 'alarm shift; exec @ARGV or exit 127' "$TIMEOUT" "$@" </dev/null; }

# why <exit code> <stderr/stdout file>: one line that explains a failed herdr call
why() {
  local msg
  if [[ $1 == 142 ]]; then echo "no answer within ${TIMEOUT}s"; return; fi
  msg="$(jq -r '.error.message // empty' "$2" 2>/dev/null | head -1)"
  [[ -n $msg ]] || msg="$(head -1 "$2")"
  echo "${msg:-herdr exited with code $1}"
}

# ── help ──────────────────────────────────────────────────────────────────────

show_help() {
  cat <<'HELP'
Herdr commands (h = herdr). Every command also takes --help.

1. SESSIONS
  hs      herdr-sessions           all sessions, running and stopped
2. WORKSPACES
  hw      herdr-workspaces [name]  workspaces of this session, or of session <name>
3. TABS
  ht      herdr-tabs [name]        tabs
4. PANES
  hp      herdr-panes [name]       panes and the program that runs in each
5. AGENTS
  ha      herdr-agents [name]      agents; blocked first, then working, done, idle
6. ALL SESSIONS
  haa     herdr-agents-all         agents of every running session
          haa --blocked --working  only these states (also --idle --done --unknown)
          hw --all                 --all works for hw, ht, hp and ha
7. GO TO
  hgo     herdr-goto [text]        search panes and agents, Enter jumps there
          Ctrl+n / Ctrl+p move · Enter go · Esc cancel · Alt+j / Alt+k also move
8. PRACTICE (no AI agent, no cost)
  hlab    herdr-lab-agent          hlab blocked mobile-tests   (Ctrl+c ends it)
          hlab working api-dev --then idle --after 10

  hhelp   herdr-help               this page
          herdr-pretty             herdr-pretty --session work agent list

Options for lists: --json (for scripts) · --full (nothing shortened)
Native JSON is unchanged: herdr agent list

KEYS (prefix Ctrl+t, then)      lowercase and Shift are different keys
  f go to       o workspaces    r resize mode    Shift+r reload config
  [ copy mode   q detach        g split right    v split down
HELP
}

usage() {
  case $1 in
    sessions) echo "Usage: herdr-sessions (hs) [--json] [--full]
All local herdr sessions, running and stopped." ;;
    workspaces | tabs | panes) echo "Usage: herdr-$1 (h${1:0:1}) [session] [--all] [--json] [--full]
The $1 of this session, of [session], or of every running session (--all)." ;;
    agents) echo "Usage: herdr-agents (ha) [session] [--all] [state filters] [--json] [--full]
       herdr-agents-all (haa) [--session name] [state filters] [--json] [--full]
State filters: --blocked --working --done --idle --unknown (combine them freely).
Done means finished and not looked at yet, as the herdr server sees it. An open
herdr window counts on its own, so its Done badge can differ." ;;
    goto) echo "Usage: herdr-goto (hgo) [search text]
Pick a pane or agent from every running session and go there.
Ctrl+n/Ctrl+p or Alt+j/Alt+k move, Enter goes, Esc cancels, Ctrl+/ hides the preview.
In another session it selects the target there, then attaches (outside herdr) or
tells you how to switch (inside herdr, which does not allow nested clients)." ;;
    lab) echo "Usage: herdr-lab-agent (hlab) <working|blocked|idle> <name> [--then <state> --after <seconds>]
Shows a simulated agent 'sim-<name>' in this pane until you press Ctrl+c.
To see Done: hlab working demo --then idle --after 10, then go to another tab." ;;
    pretty) echo "Usage: herdr-pretty [--session name] <session|workspace|tab|pane|agent> list [options]
The native list commands as tables. Same options as herdr-agents and the others." ;;
    help) echo "Usage: herdr-help (hhelp)
Short list of all herdr commands and keys." ;;
  esac
}

# ── data ──────────────────────────────────────────────────────────────────────

load_sessions() {
  need herdr "Install it with ./install.sh"
  need jq "Install it with ./install.sh"
  TMP="$(mktemp -d)" || die "cannot create a temporary directory"
  trap 'rm -rf "$TMP"' EXIT
  local rc
  { limit herdr session list --json >"$TMP/sessions" 2>"$TMP/err"; } 2>/dev/null
  rc=$?
  ((rc == 0)) || die "cannot list sessions: $(why "$rc" "$TMP/err")"
  jq -e '.sessions | type == "array"' "$TMP/sessions" >/dev/null 2>&1 \
    || die "cannot list sessions: herdr's answer is not valid JSON"
}

running_sessions() { jq -r '.sessions[] | select(.running) | .name' "$TMP/sessions"; }

# the session this shell belongs to: herdr's socket in a pane, else the default one
current_session() {
  local name socket
  if [[ -z ${HERDR_SOCKET_PATH:-} ]]; then
    jq -r 'first(.sessions[] | select(.default) | .name) // "default"' "$TMP/sessions"
    return
  fi
  while IFS=$'\t' read -r name socket; do
    [[ $socket == "$HERDR_SOCKET_PATH" || $socket -ef $HERDR_SOCKET_PATH ]] && { echo "$name"; return; }
  done < <(jq -r '.sessions[] | "\(.name)\t\(.socket_path)"' "$TMP/sessions")
  return 1
}

# require_running <session>: exit with the reason when it cannot be listed
require_running() {
  local state
  state="$(jq -r --arg n "$1" 'first(.sessions[] | select(.name == $n) | .running) | tostring' "$TMP/sessions")"
  case $state in
    true) ;;
    false) die "session '$1' is stopped. Start it with: herdr session attach $1" ;;
    *) die "no session named '$1'. Known: $(jq -r '[.sessions[].name] | join(", ")' "$TMP/sessions")" ;;
  esac
}

# processes <session>: {pane id: program name}. The name only, never its arguments.
processes() {
  local pane
  jq -r '.result.snapshot.panes[]?.pane_id' "$TMP/snapshot" | while IFS= read -r pane; do
    limit herdr --session "$1" pane process-info --pane "$pane" 2>/dev/null
    # one slow answer means they all are: stop instead of waiting for every pane
    [[ $? == 142 ]] && break
  done 2>/dev/null | jq -s '[.[].result.process_info | select(. != null)
    | .foreground_process_group_id as $leader
    | {key: .pane_id, value: (.foreground_processes
        | (map(select(.pid == $leader))[0] // .[-1] // {})
        | (.name // .argv0 // "-") | ltrimstr("-") | split("/")[-1])}] | from_entries'
}

# load_snapshots <kind> <session>…: writes $TMP/data, returns 3 if some failed, 1 if all did
load_snapshots() {
  local kind="$1" name i=0 failed=0 rc
  shift
  for name in "$@"; do
    ((i += 1))
    { limit herdr --session "$name" api snapshot >"$TMP/$i.out" 2>"$TMP/$i.err"
      echo $? >"$TMP/$i.rc"; } 2>/dev/null &
  done
  wait
  i=0
  : >"$TMP/list"
  for name in "$@"; do
    ((i += 1))
    rc="$(cat "$TMP/$i.rc")"
    if ((rc != 0)); then
      warn "session '$name': $(why "$rc" "$TMP/$i.err")"
    elif ! jq -e '.result.snapshot | type == "object"' "$TMP/$i.out" >/dev/null 2>&1; then
      warn "session '$name': herdr's answer is not a valid snapshot"
    else
      mv "$TMP/$i.out" "$TMP/snapshot"
      echo '{}' >"$TMP/processes"
      [[ $kind != panes ]] || processes "$name" >"$TMP/processes"
      jq -c --arg name "$name" --slurpfile p "$TMP/processes" \
        '{session: $name, snapshot: .result.snapshot, processes: $p[0]}' "$TMP/snapshot" >>"$TMP/list"
      continue
    fi
    ((failed += 1))
  done
  jq -s . "$TMP/list" >"$TMP/data"
  ((failed == 0)) && return 0
  ((failed == $#)) && return 1
  return 3
}

# render <kind> <format: table|json|numbered> <full: true|false> <states JSON> <input file>
render() {
  local color=false width=0
  if [[ $2 != json && $TTY == true && -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb ]]; then color=true; fi
  # the picker is always on a terminal, although its list goes through a pipe
  if [[ $2 == numbered && -z ${NO_COLOR:-} ]]; then color=true; fi
  # HERDR_CLI_WIDTH: fixed table width, used by the tests
  if [[ $2 == table && $3 == false ]]; then
    if [[ -n ${HERDR_CLI_WIDTH:-} ]]; then width=$HERDR_CLI_WIDTH
    elif [[ $TTY == true ]]; then width="$({ stty size </dev/tty; } 2>/dev/null | cut -d' ' -f2)"; fi
  fi
  jq -r --arg kind "$1" --arg format "$2" --argjson full "$3" --argjson states "$4" \
    --argjson color "$color" --argjson max_width "${width:-0}" --arg home "$HOME" \
    -f "$(dirname "$SELF")/cli.jq" "$5"
}

# ── commands ──────────────────────────────────────────────────────────────────

cmd_list() {
  local kind="$1" session='' all=false format=table full=false states='' rc=0 name empty
  local targets=()
  shift
  while (($#)); do
    case $1 in
      -h | --help) usage "$kind"; return 0 ;;
      --json) format=json ;;
      --full) full=true ;;
      --all) all=true ;;
      --session)
        [[ -n ${2:-} ]] || die "--session needs a name" 2
        session="$2"
        shift ;;
      --blocked | --working | --done | --idle | --unknown)
        [[ $kind == agents ]] || die "$1 works only for agents" 2
        states="$states${states:+,}\"${1#--}\"" ;;
      -*) die "unknown option $1 (see $ME --help)" 2 ;;
      *)
        [[ -z $session ]] || die "only one session name, please (see $ME --help)" 2
        session="$1" ;;
    esac
    shift
  done
  if [[ $kind == sessions && ( -n $session || $all == true ) ]]; then
    die "takes no session name: it always lists all of them" 2
  fi

  load_sessions
  if [[ $kind == sessions ]]; then
    if [[ $format == table ]] && jq -e '.sessions == []' "$TMP/sessions" >/dev/null; then
      echo "No herdr sessions. Start one with: herdr" >&2
      return 0
    fi
    render sessions "$format" "$full" '[]' "$TMP/sessions" || die "cannot read herdr's answer"
    return
  fi

  if [[ -n $session ]]; then
    require_running "$session"
    targets=("$session")
  elif [[ $all == true ]]; then
    while IFS= read -r name; do targets+=("$name"); done < <(running_sessions)
    if ((${#targets[@]} == 0)); then
      [[ $format == json ]] && echo '[]'
      echo "No running herdr sessions." >&2
      return 0
    fi
  else
    session="$(current_session)" || die "this shell's herdr server is not a local session. Name one: $ME <session>"
    require_running "$session"
    targets=("$session")
  fi

  load_snapshots "$kind" "${targets[@]}" || rc=$?
  ((rc == 1)) && return 1
  render "$kind" "$format" "$full" "[$states]" "$TMP/data" >"$TMP/table" 2>/dev/null \
    || die "cannot read herdr's answer"
  if [[ ! -s $TMP/table ]]; then
    empty="No $kind"
    [[ -z $states ]] || empty="$empty with status $(tr -d '"' <<<"${states//,/ or }")"
    if [[ $all == true ]]; then echo "$empty in ${#targets[@]} running session(s)." >&2
    else echo "$empty in session '$session'." >&2; fi
  fi
  cat "$TMP/table"
  return "$rc"
}

cmd_pretty() {
  local group session=()
  while [[ ${1:-} == -* ]]; do
    case $1 in
      -h | --help) usage pretty; return 0 ;;
      --session)
        [[ -n ${2:-} ]] || die "--session needs a name" 2
        session=(--session "$2")
        shift 2 ;;
      *) die "unknown option $1 (see herdr-pretty --help)" 2 ;;
    esac
  done
  group="${1:-}"
  case "$group ${2:-}" in
    "session list" | "workspace list" | "tab list" | "pane list" | "agent list") shift 2 ;;
    " ") usage pretty >&2; return 2 ;;
    *) die "only these have a table: session, workspace, tab, pane and agent list. For the rest use: herdr $*" 2 ;;
  esac
  cmd_list "${group}s" ${session[@]+"${session[@]}"} "$@"
}

# focus_pane <session> <tab> <pane> <has agent: true|false>
# herdr focuses an agent by pane id. A plain pane has no such command: open its
# tab, then step into it from a neighbour that borders it.
focus_pane() {
  local h=(limit herdr --session "$1") tab="$2" pane="$3" step dir back from
  if [[ $4 == true ]]; then
    "${h[@]}" agent focus "$pane" >/dev/null 2>"$TMP/err" && return 0
  fi
  "${h[@]}" tab focus "$tab" >/dev/null 2>"$TMP/err" || return 1
  focused() { "${h[@]}" api snapshot 2>/dev/null | jq -e --arg p "$pane" --arg t "$tab" \
    'any(.result.snapshot.layouts[]; .tab_id == $t and .focused_pane_id == $p)' >/dev/null; }
  focused && return 0
  for step in "left right" "right left" "up down" "down up"; do
    dir="${step% *}" back="${step#* }"
    from="$("${h[@]}" pane neighbor --pane "$pane" --direction "$dir" 2>/dev/null \
      | jq -r '.result.neighbor.neighbor_pane_id // empty')"
    [[ -n $from ]] || continue
    [[ "$("${h[@]}" pane neighbor --pane "$from" --direction "$back" 2>/dev/null \
      | jq -r '.result.neighbor.neighbor_pane_id // empty')" == "$pane" ]] || continue
    "${h[@]}" pane focus --pane "$from" --direction "$back" >/dev/null 2>&1
    focused && return 0
  done
  echo "opened the tab, but could not select pane $pane in it" >"$TMP/err"
  return 1
}

cmd_goto() {
  local query='' rc=0 pick row session tab pane has_agent here='' name
  local targets=()
  case ${1:-} in
    -h | --help) usage goto; return 0 ;;
    -*) die "unknown option $1 (see herdr-goto --help)" 2 ;;
  esac
  query="$*"
  need fzf "Install it with ./install.sh, or use herdr's own picker: Ctrl+t then f"
  load_sessions
  while IFS= read -r name; do targets+=("$name"); done < <(running_sessions)
  ((${#targets[@]})) || die "no running herdr sessions. Start one with: herdr"
  load_snapshots goto "${targets[@]}" || rc=$?
  ((rc == 1)) && return 1
  render goto json false '[]' "$TMP/data" >"$TMP/rows" && render goto numbered false '[]' "$TMP/data" >"$TMP/lines" \
    || die "cannot read herdr's answer"
  [[ -s $TMP/lines ]] || die "no panes in the running sessions"

  pick="$(fzf --ansi --no-multi --delimiter=$'\t' --with-nth=2.. --header-lines=1 \
    --query="$query" --prompt='go to ❯ ' \
    --bind='ctrl-n:down,ctrl-p:up,alt-j:down,alt-k:up,enter:accept,esc:abort' \
    --preview="$(printf '%q _preview %q {1}' "$SELF" "$TMP/rows")" --preview-window='down,7,wrap' \
    <"$TMP/lines")"
  rc=$?
  case $rc in
    0) ;;
    1) die "nothing matches" ;;
    130) return 130 ;;
    *) die "fzf failed (exit $rc)" ;;
  esac

  row="$(jq -r --argjson i "${pick%%$'\t'*}" '.[$i] | [.session, .tab_id, .pane_id, (.agent != null)] | @tsv' "$TMP/rows")"
  IFS=$'\t' read -r session tab pane has_agent <<<"$row"
  [[ ${HERDR_ENV:-} != 1 ]] || here="$(current_session)" || here=''
  focus_pane "$session" "$tab" "$pane" "$has_agent" || die "session '$session': $(why 1 "$TMP/err")"
  [[ $session != "$here" ]] || return 0
  if [[ ${HERDR_ENV:-} == 1 ]]; then
    # herdr has no command to switch a client to another session and refuses to
    # run inside itself, so the switch stays a visible, manual step
    printf 'Selected pane %s in session %s. To go there:\n  1. Ctrl+t then q   (detach; everything keeps running)\n  2. herdr session attach %q\n' \
      "$pane" "$session" "$session"
  else
    rm -rf "$TMP"
    exec herdr session attach "$session"
  fi
}

# details for the picker: names, ids and paths, never terminal contents or titles
cmd_preview() {
  [[ ${2:-} =~ ^[0-9]+$ ]] || return 0
  jq -r --argjson i "$2" '.[$i] | to_entries[] | select(.value != null)
    | "\(.key | (. + "              ")[:14])\(.value | tostring | gsub("\\p{Cc}"; " "))"' "$1"
}

cmd_lab() {
  local state='' name='' next='' after='' existing sleeper='' label
  while (($#)); do
    case $1 in
      -h | --help) usage lab; return 0 ;;
      --then | --after)
        [[ -n ${2:-} ]] || die "$1 needs a value (see herdr-lab-agent --help)" 2
        if [[ $1 == --then ]]; then next="$2"; else after="$2"; fi
        shift ;;
      -*) die "unknown option $1 (see herdr-lab-agent --help)" 2 ;;
      *) if [[ -z $state ]]; then state="$1"; elif [[ -z $name ]]; then name="$1"
         else die "too many arguments (see herdr-lab-agent --help)" 2; fi ;;
    esac
    shift
  done
  [[ -n $state && -n $name ]] || { usage lab >&2; return 2; }
  case $state in
    working | blocked | idle) ;;
    done) die "herdr sets Done itself. Try: hlab working $name --then idle --after 10, then go to another tab" 2 ;;
    *) die "state must be working, blocked or idle" 2 ;;
  esac
  [[ $name =~ ^[a-z][a-z0-9_-]{0,27}$ ]] || die "name: lowercase letters, digits, - and _, at most 28" 2
  if [[ -n $next$after ]]; then
    case $next in working | blocked | idle) ;; *) die "--then needs working, blocked or idle" 2 ;; esac
    [[ $after =~ ^[1-9][0-9]{0,4}$ ]] || die "--after needs a number of seconds" 2
  fi
  [[ ${HERDR_ENV:-} == 1 && -n ${HERDR_PANE_ID:-} ]] || die "run it inside a herdr pane"
  need herdr "Install it with ./install.sh"
  need jq "Install it with ./install.sh"

  # herdr lets any report replace a real agent's state, so check first
  existing="$(limit herdr pane get "$HERDR_PANE_ID" 2>/dev/null)" || die "cannot read this pane from herdr"
  existing="$(jq -er '.result.pane | (.agent // "")' <<<"$existing" 2>/dev/null)" || die "cannot read this pane from herdr"
  [[ -z $existing ]] || die "this pane already has an agent ($existing). Use an empty pane"

  label="sim-$name"
  report() {
    limit herdr pane report-agent "$HERDR_PANE_ID" --source "$LAB_SOURCE" --agent "$label" \
      --state "$1" --message "simulated agent" >/dev/null
  }
  # shellcheck disable=SC2317,SC2329 # called by the trap
  cleanup() {
    trap '' INT TERM HUP
    [[ -z $sleeper ]] || kill "$sleeper" 2>/dev/null
    limit herdr pane release-agent "$HERDR_PANE_ID" --source "$LAB_SOURCE" --agent "$label" >/dev/null 2>&1
  }
  trap cleanup EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
  report "$state" || die "herdr did not accept the report"
  echo "Simulated agent $label is $state in pane $HERDR_PANE_ID. Ctrl+c ends it."
  # herdr drops an agent once its pane is back at the shell prompt, so this
  # process stays in the foreground. `wait` lets the traps run at once.
  if [[ -n $next ]]; then
    sleep "$after" & sleeper=$!
    wait "$sleeper"
    report "$next" || die "herdr did not accept the report"
    echo "Simulated agent $label is now $next."
  fi
  while :; do
    sleep 86400 & sleeper=$!
    wait "$sleeper"
  done
}

command="${1:-help}"
(($#)) && shift
case $command in
  sessions | workspaces | tabs | panes | agents) ME="herdr-$command"; cmd_list "$command" "$@" ;;
  agents-all) ME=herdr-agents-all; cmd_list agents --all "$@" ;;
  goto) ME=herdr-goto; cmd_goto "$@" ;;
  lab) ME=herdr-lab-agent; cmd_lab "$@" ;;
  pretty) ME=herdr-pretty; cmd_pretty "$@" ;;
  help) case ${1:-} in -h | --help) usage help ;; '') show_help ;; *) die "takes no arguments" 2 ;; esac ;;
  _preview) cmd_preview "$@" ;;
  *) die "unknown command '$command'" 2 ;;
esac
