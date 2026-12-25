#!/usr/bin/env bash
# .config/herdr/cli.sh against real herdr servers in a throwaway HOME: sessions,
# focus, the picker and the practice agent. Never touches the user's own servers:
# every call runs with a clean environment that only knows the temporary HOME.
# shellcheck disable=SC2016 # $HERDR_PANE_ID belongs to the shell in the pane
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
CLI="$PWD/.config/herdr/cli.sh"
# short path: a unix socket path is limited to about 100 characters
tmp="$(mktemp -d /tmp/herdr-test.XXXXXX)" || exit 1
# herdr reports resolved paths (/tmp is a link on macOS)
[[ $(uname) != Darwin ]] || tmp="/private$tmp"
clean() { env -i HOME="$tmp" XDG_CONFIG_HOME="$tmp" PATH="$PATH" TERM=xterm-256color LANG=en_US.UTF-8 SHELL=/bin/sh "$@"; }
H() { clean herdr "$@"; }
C() { clean "$CLI" "$@"; }
finish() {
  H server stop >/dev/null 2>&1
  H --session two server stop >/dev/null 2>&1
  wait
  rm -rf "$tmp"
}
trap finish EXIT
failures=0
pass() { printf 'ok   %s\n' "$1"; }
flunk() { printf 'FAIL %s\n' "$1"; failures=$((failures + 1)); }
# soon <name> <command…>: the command must succeed within 10 seconds
soon() {
  local name="$1" i
  shift
  for ((i = 0; i < 50; i++)); do
    if "$@" >/dev/null 2>&1; then pass "$name"; return; fi
    sleep 0.2
  done
  flunk "$name"
  C agents-all 2>&1 | sed 's/^/  /'
}
agent_is() { [[ "$(C agents --json 2>/dev/null | jq -r --arg p "$1" '[.[] | select(.pane_id == $p)][0] | "\(.agent) \(.status)"')" == "$2" ]]; }
no_agent() { [[ "$(C agents --json 2>/dev/null | jq --arg p "$1" 'any(.pane_id == $p)')" == false ]]; }
focused() { [[ "$(H --session "$1" api snapshot | jq -r .result.snapshot.focused_pane_id)" == "$2" ]]; }
shows() { [[ "$(H pane read "$1" --source visible)" == *"$2"* ]]; }
pane() { jq -r '.result | (.root_pane // .pane).pane_id'; }

mkdir -p "$tmp/herdr"
printf 'onboarding = false\n[terminal]\ndefault_shell = "/bin/sh"\n' > "$tmp/herdr/config.toml"
clean herdr server >/dev/null 2>&1 &
clean herdr --session two server >/dev/null 2>&1 &
soon "two servers start" eval '[[ "$(C sessions --json | jq "map(select(.status == \"running\")) | length")" == 2 ]]'

main="$(H workspace create --cwd "$tmp" --label "main work" --focus | pane)"
right="$(H pane split "$main" --direction right --no-focus | pane)"
low="$(H pane split "$right" --direction down --no-focus | pane)"
tab2="$(H tab create --workspace "${main%%:*}" --label tests --no-focus | pane)"
other="$(H --session two workspace create --cwd "$tmp" --label "other work" --focus | pane)"
other2="$(H --session two tab create --workspace "${other%%:*}" --no-focus | pane)"

echo "── lists without an attached client"
[[ $main == "$other" ]] && pass "pane ids repeat across sessions" || flunk "expected equal ids: $main $other"
[[ "$(C workspaces --all --json | jq -r 'map(.session + ":" + .workspace) | sort | join(",")')" == "default:main work,two:other work" ]] \
  && pass "workspaces of both sessions" || flunk "workspaces of both sessions"
[[ "$(C panes --json | jq length)" == 4 ]] && pass "panes of this session" || flunk "panes of this session"
C panes --json | jq -e 'all(.process == "sh" or .process == "bash" or .process == "dash")' >/dev/null \
  && pass "process names" || { flunk "process names"; C panes; }
C agents two >/dev/null 2>&1 && pass "no agents is not an error" || flunk "no agents is not an error"

echo "── practice agent"
H pane run "$tab2" "'$CLI' lab working demo --then idle --after 3" >/dev/null
soon "reported as working" agent_is "$tab2" "sim-demo working"
soon "working, then idle in an unviewed tab is done" agent_is "$tab2" "sim-demo done"
H agent focus "$tab2" >/dev/null
soon "viewing it turns done into idle" agent_is "$tab2" "sim-demo idle"
sleep 3
agent_is "$tab2" "sim-demo idle" && pass "stays until it is ended" || flunk "stays until it is ended"
H pane send-keys "$tab2" ctrl+c >/dev/null
soon "Ctrl+c removes it" no_agent "$tab2"
H pane run "$tab2" "'$CLI' lab blocked demo & echo \$! > '$tmp/pid'; wait" >/dev/null
soon "reported as blocked" agent_is "$tab2" "sim-demo blocked"
kill -TERM "$(cat "$tmp/pid")"
soon "TERM removes it" no_agent "$tab2"
# a real integration's report, kept alive by a foreground process
H pane run "$right" 'herdr pane report-agent "$HERDR_PANE_ID" --source someone --agent claude --state working; sleep 60' >/dev/null
soon "another agent is active" agent_is "$right" "claude working"
clean HERDR_ENV=1 HERDR_PANE_ID="$right" "$CLI" lab idle demo >/dev/null 2>&1
[[ $? == 1 ]] && agent_is "$right" "claude working" && pass "a real agent is not overwritten" || flunk "a real agent is not overwritten"

if command -v fzf >/dev/null; then
  echo "── go to, with real keys in a pane"
  # fzf shows its prompt before it accepts keys
  pick() { H pane run "$1" "'$CLI' goto '$2'" >/dev/null; soon "picker opens for '$2'" shows "$1" "go to ❯"; sleep 0.5; }
  H tab focus "${main%%:*}:t1" >/dev/null
  pick "$main" "claude"
  H pane send-keys "$main" enter >/dev/null
  soon "Enter focuses the agent" focused default "$right"
  pick "$main" "$low"
  H pane send-keys "$main" enter >/dev/null
  soon "a plain pane inside a split" focused default "$low"
  H tab focus "${main%%:*}:t1" >/dev/null
  H pane zoom "$right" --on >/dev/null
  pick "$main" "$low"
  H pane send-keys "$main" enter >/dev/null
  soon "a plain pane behind a zoomed one" focused default "$low"
  H pane zoom "$low" --off >/dev/null
  pick "$main" "default tests"
  H pane send-keys "$main" enter >/dev/null
  soon "another tab" focused default "$tab2"
  pick "$main" "two $other2"
  H pane send-keys "$main" enter >/dev/null
  soon "other session: explains how to switch" shows "$main" "herdr session attach two"
  soon "other session: target is selected there" focused two "$other2"
  H pane send-keys "$main" ctrl+l >/dev/null
  pick "$main" "claude"
  H pane send-keys "$main" esc >/dev/null
  sleep 0.5
  focused default "$tab2" && pass "Esc changes nothing" || flunk "Esc changes nothing"
fi

echo "── a session that ends"
H --session two server stop >/dev/null
soon "listed as stopped" eval '[[ "$(C sessions --json | jq -r ".[] | select(.session == \"two\").status")" == stopped ]]'
C agents two >/dev/null 2>&1; [[ $? == 1 ]] && pass "stopped: exit 1" || flunk "stopped: exit 1"
C agents-all >/dev/null 2>&1 && pass "skipped by agents-all" || flunk "skipped by agents-all"
[[ "$(C sessions --json | jq -r '.[] | select(.session == "two").status')" == stopped ]] \
  && pass "listing never starts it" || flunk "listing never starts it"

printf '\n'
((failures == 0)) || { echo "$failures live herdr test(s) failed"; exit 1; }
echo "Live herdr tests passed (isolated servers)"
