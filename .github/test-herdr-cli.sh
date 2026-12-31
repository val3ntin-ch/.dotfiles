#!/usr/bin/env bash
# .config/herdr/cli.sh against a fake herdr: formatting, failures, filters, wrappers.
# Real servers are covered by test-herdr-live.sh.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
ROOT="$PWD"
CLI="$ROOT/.config/herdr/cli.sh"
tmp="$(mktemp -d)" || exit 1
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" FIX="$tmp/fix" HERDR_CLI_TIMEOUT=1
mkdir -p "$HOME" "$FIX" "$tmp/bin" "$tmp/nofzf"
unset HERDR_ENV HERDR_SOCKET_PATH HERDR_PANE_ID HERDR_CLI_WIDTH NO_COLOR
failures=0
pass() { printf 'ok   %s\n' "$1"; }
flunk() { printf 'FAIL %s\n' "$1"; failures=$((failures + 1)); }
# run <args>: sets $out, $err and $rc
run() { out="$("$CLI" "$@" 2>"$tmp/err")"; rc=$?; err="$(cat "$tmp/err")"; }
is() { if [[ $2 == "$3" ]]; then pass "$1"; else flunk "$1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fi; }
has() { if [[ $2 == *"$3"* ]]; then pass "$1"; else flunk "$1"; printf '  missing: %s\n  in: %s\n' "$3" "$2"; fi; }
hasnt() { if [[ $2 != *"$3"* ]]; then pass "$1"; else flunk "$1"; printf '  unexpected: %s\n' "$3"; fi; }
calls() { cat "$FIX/calls"; }

cat > "$tmp/bin/herdr" <<'STUB'
#!/bin/sh
echo "$*" >> "$FIX/calls"
session=default
[ "$1" = --session ] && { session=$2; shift 2; }
case "$1 $2" in
  "session list") cat "$FIX/sessions.json"; exit "$(cat "$FIX/sessions.rc" 2>/dev/null || echo 0)" ;;
  "api snapshot")
    [ -e "$FIX/$session.hang" ] && exec sleep 20
    [ -e "$FIX/$session.json" ] && exec cat "$FIX/$session.json"
    echo '{"error":{"code":"server_not_running","message":"no server for '"$session"'"}}' >&2; exit 1 ;;
  "pane process-info")
    echo '{"result":{"process_info":{"pane_id":"'"$4"'","foreground_process_group_id":7,"foreground_processes":[{"pid":9,"name":"child"},{"pid":7,"name":"nvim","cmdline":"nvim SECRET-ARG"}]}}}' ;;
  "session attach") echo "ATTACHED $3" ;;
  "agent focus"|"tab focus") echo '{"result":{}}' ;;
  *) echo "unexpected: $*" >&2; exit 2 ;;
esac
STUB
cat > "$tmp/bin/fzf" <<'STUB'
#!/bin/sh
cat > "$FIX/fzf-input"
printf '%s\n' "$@" > "$FIX/fzf-args"
[ -n "$FZF_EXIT" ] && exit "$FZF_EXIT"
grep -- "$FZF_PICK" "$FIX/fzf-input" | head -1
STUB
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"

session() { printf '{"name":"%s","default":%s,"running":%s,"session_dir":"%s","socket_path":"%s"}' "$1" "$2" "$3" "$HOME/.config/herdr/$1" "$FIX/$1.sock"; }
sessions() { local IFS=,; printf '{"sessions":[%s]}' "$*" > "$FIX/sessions.json"; }
sessions "$(session default true true)" "$(session work false true)" "$(session old false false)"

cat > "$FIX/default.json" <<JSON
{"result":{"snapshot":{
 "workspaces":[{"workspace_id":"w1","label":"web app","number":1,"tab_count":2,"pane_count":3,"agent_status":"blocked"},
               {"workspace_id":"w2","label":"日本語 ✅","number":2,"tab_count":1,"pane_count":1,"agent_status":"unknown"}],
 "tabs":[{"tab_id":"w1:t1","workspace_id":"w1","label":"code","pane_count":2,"agent_status":"blocked"},
         {"tab_id":"w1:t2","workspace_id":"w1","label":"tests","pane_count":1,"agent_status":"working"},
         {"tab_id":"w2:t1","workspace_id":"w2","label":"1","pane_count":1,"agent_status":"unknown"}],
 "panes":[{"pane_id":"w1:p1","tab_id":"w1:t1","workspace_id":"w1","agent_status":"idle","cwd":"$HOME/my projects/web"},
          {"pane_id":"w1:p2","tab_id":"w1:t1","workspace_id":"w1","agent_status":"blocked","cwd":"$HOME","label":"right"},
          {"pane_id":"w1:p3","tab_id":"w1:t2","workspace_id":"w1","agent_status":"working","cwd":"/srv/a/very/long/directory/that/does/not/fit/project"},
          {"pane_id":"w2:p1","tab_id":"w2:t1","workspace_id":"w2","agent_status":"unknown","cwd":"$HOME-other"}],
 "agents":[{"pane_id":"w1:p1","tab_id":"w1:t1","workspace_id":"w1","agent":"claude","agent_status":"idle","cwd":"$HOME","agent_session":{"value":"SECRET-ID"},"terminal_title":"SECRET-TITLE"},
           {"pane_id":"w1:p2","tab_id":"w1:t1","workspace_id":"w1","agent":"codex","name":"reviewer","agent_status":"blocked","cwd":"$HOME"},
           {"pane_id":"w1:p3","tab_id":"w1:t2","workspace_id":"w1","agent":"claude","agent_status":"working"}]
}}}
JSON
# same pane id as in "default", an escape sequence in a label, and missing fields
cat > "$FIX/work.json" <<'JSON'
{"result":{"snapshot":{
 "workspaces":[{"workspace_id":"w1","label":"api\u001b[31m\tx"}],
 "panes":[{"pane_id":"w1:p1","tab_id":"w1:t9","workspace_id":"w1"},{"pane_id":"w1:p7"}],
 "agents":[{"pane_id":"w1:p1","agent":"claude","agent_status":"done"}]
}}}
JSON

echo "── sessions"
run sessions
is "exit code" "$rc" 0
has "running session" "$out" "work     running  ~/.config/herdr/work"
has "stopped session" "$out" "old      stopped"

echo "── agents"
run agents
is "blocked first, then working, then idle" "$(awk 'NR>1' <<<"$out" | grep -oE 'blocked|working|idle' | tr '\n' ' ')" "blocked working idle "
has "name with its kind" "$out" "reviewer (codex)"
# shellcheck disable=SC2088 # a literal ~ in the output
has "path with a space, home as ~" "$out" "~/my projects/web"
hasnt "no session ids or titles" "$out" SECRET
hasnt "no colour in a pipe" "$out" $'\e'
run agents --json
is "json is valid and complete" "$(jq -r 'length, .[0].agent' <<<"$out" | tr '\n' ' ')" "3 reviewer "
hasnt "json has no session ids or titles" "$out" SECRET
run agents work
has "missing fields fall back to ids" "$out" "w1:t9"
hasnt "control characters are removed from labels" "$out" $'\e'
positional="$out"
run agents --session work; is "--session equals the argument" "$out" "$positional"

echo "── workspaces, tabs, panes"
run workspaces
has "workspace row" "$out" "default  web app    2     3      blocked"
has "wide characters stay aligned" "$out" "日本語 ✅  1     1      -"
run tabs; has "tab row" "$out" "default  web app    tests  1      working"
run panes
has "pane label" "$out" "w1:p2 right"
has "program of the pane" "$out" nvim
hasnt "no program arguments" "$out" SECRET
has "similar path is not home" "$out" "$HOME-other"

echo "── width"
out="$(HERDR_CLI_WIDTH=80 "$CLI" agents)"
longest="$(jq -Rrs 'split("\n") | map(length) | max' <<<"$out")"
if ((longest <= 80)); then pass "fits 80 columns"; else flunk "fits 80 columns (got $longest)"; fi
has "long directory keeps its end" "$out" "/project"
has "and shows that it was cut" "$out" "…"
out="$(HERDR_CLI_WIDTH=80 "$CLI" agents --full)"
has "--full shortens nothing" "$out" "/srv/a/very/long/directory/that/does/not/fit/project"
has "--full keeps the home path" "$out" "$HOME/my projects/web"

echo "── colour"
pty() {
  if [[ $(uname) == Darwin ]]; then script -q /dev/null "$@" </dev/null
  else script -qec "$(printf '%q ' "$@")" /dev/null </dev/null; fi
}
has "colour on a terminal" "$(TERM=xterm-256color pty "$CLI" agents)" $'\e[31m'
hasnt "NO_COLOR" "$(NO_COLOR=1 TERM=xterm-256color pty "$CLI" agents)" $'\e[31m'

for cols in 60 150; do
  out="$(NO_COLOR=1 TERM=xterm-256color pty sh -c "stty cols $cols; exec '$CLI' agents 2>/dev/null" | tr -d '\r')"
  longest="$(jq -Rrs 'split("\n") | map(length) | max' <<<"$out")"
  case $cols in
    60) if ((longest > 40 && longest <= 60)); then pass "narrow terminal"; else flunk "narrow terminal (60 columns, got $longest)"; fi ;;
    150) has "wide terminal shortens nothing" "$out" "/srv/a/very/long/directory/that/does/not/fit/project" ;;
  esac
done

echo "── all sessions"
: > "$FIX/calls"
run agents-all
is "exit code" "$rc" 0
is "same pane id in two sessions stays two rows" "$(grep -c 'w1:p1' <<<"$out")" 2
hasnt "stopped session is not contacted" "$(calls)" "--session old"
hasnt "never attaches" "$(calls)" attach
run agents-all --blocked --done
is "filters combine" "$(awk 'NR>1' <<<"$out" | grep -oE 'blocked|done' | tr '\n' ' ')" "blocked done "
run agents-all --session work; is "--session limits it" "$(awk 'NR>1 {print $1}' <<<"$out")" work
run agents-all --session work --blocked
is "no match: exit 0" "$rc" 0
has "no match: says so" "$err" "No agents with status blocked"
sessions "$(session default true true)" "$(session work false true)" "$(session hung false true)"
touch "$FIX/hung.hang"
SECONDS=0
run agents-all
took=$SECONDS
is "one session hangs: exit 3" "$rc" 3
has "one session hangs: named" "$err" "session 'hung': no answer within 1s"
has "one session hangs: others shown" "$out" "work"
if ((took <= 5)); then pass "one session hangs: bounded"; else flunk "took ${took}s"; fi
run agents-all --json; is "json stays valid when partial" "$(jq length <<<"$out")" 4
echo 'not json' > "$FIX/work.json"
rm "$FIX/hung.hang"
run agents-all
is "malformed and unavailable: exit 3" "$rc" 3
has "malformed answer named" "$err" "session 'work': herdr's answer is not a valid snapshot"
has "unavailable session named" "$err" "session 'hung': no server for hung"

echo "── errors and empty states"
run agents work; is "malformed only: exit 1" "$rc" 1; is "malformed only: no table" "$out" ""
echo '{"result":{"snapshot":{"workspaces":[],"tabs":[],"panes":[],"agents":[]}}}' > "$FIX/work.json"
run agents work; is "no agents: exit 0" "$rc" 0; has "no agents: says so" "$err" "No agents in session 'work'"
run agents work --json; is "no agents: json" "$out" "[]"
sessions "$(session default true true)" "$(session old false false)"
run agents old; is "stopped: exit 1" "$rc" 1; has "stopped: says so" "$err" "is stopped"
run agents nope; is "unknown: exit 1" "$rc" 1; has "unknown: lists names" "$err" "Known: default, old"
run agents --nope; is "bad option: exit 2" "$rc" 2
run workspaces --blocked; is "filter on the wrong list: exit 2" "$rc" 2
run pretty pane close; is "herdr-pretty refuses other commands" "$rc" 2
run agents; direct="$out"
run pretty --session default agent list; is "herdr-pretty equals herdr-agents" "$out" "$direct"
echo oops > "$FIX/sessions.json"
run sessions; is "malformed session list: exit 1" "$rc" 1
echo 1 > "$FIX/sessions.rc"
run agents-all; is "herdr fails: exit 1" "$rc" 1
rm "$FIX/sessions.rc"
sessions "$(session old false false)"
run agents-all; is "nothing runs: exit 0" "$rc" 0; has "nothing runs: says so" "$err" "No running herdr sessions"

echo "── current session"
sessions "$(session default true true)" "$(session work false true)"
touch "$FIX/work.sock"
: > "$FIX/calls"
HERDR_SOCKET_PATH="$FIX/work.sock" "$CLI" agents >/dev/null 2>&1
has "a pane's own session" "$(calls)" "--session work api snapshot"
: > "$FIX/calls"
"$CLI" agents >/dev/null
has "outside herdr: the default one" "$(calls)" "--session default api snapshot"

echo "── go to"
export FZF_PICK=reviewer
: > "$FIX/calls"
HERDR_ENV=1 HERDR_SOCKET_PATH="$FIX/default.sock" "$CLI" goto rev; is "same session: exit 0" "$?" 0
has "same session: focuses the pane" "$(calls)" "--session default agent focus w1:p2"
has "search text is passed on" "$(cat "$FIX/fzf-args")" "--query=rev"
out="$(HERDR_ENV=1 HERDR_SOCKET_PATH="$FIX/work.sock" "$CLI" goto)"
has "other session, inside herdr: explains" "$out" "herdr session attach default"
hasnt "other session, inside herdr: never attaches" "$out" ATTACHED
is "outside herdr: attaches" "$("$CLI" goto)" "ATTACHED default"
: > "$FIX/calls"
FZF_EXIT=130 "$CLI" goto; is "cancelled: exit 130" "$?" 130
hasnt "cancelled: focuses nothing" "$(calls)" focus
FZF_EXIT=1 "$CLI" goto 2>/dev/null; is "no match: exit 1" "$?" 1
"$CLI" agents --json > "$tmp/rows"
out="$("$CLI" _preview "$tmp/rows" 0)"
has "preview shows the agent" "$out" reviewer
hasnt "preview is safe" "$out" SECRET

echo "── missing tools"
for t in bash sh perl jq cat dirname basename mktemp rm head; do ln -s "$(command -v "$t")" "$tmp/nofzf/$t"; done
err="$(PATH="$tmp/nofzf" "$CLI" goto 2>&1)"; is "no fzf: exit 1" "$?" 1; has "no fzf: says so" "$err" "fzf not found"
has "no fzf: suggests the built-in Go To shortcut" "$err" "Ctrl+t then g"
err="$(PATH="$tmp/nofzf" "$CLI" agents 2>&1)"; is "no herdr: exit 1" "$?" 1; has "no herdr: says so" "$err" "herdr not found"

echo "── lab agent refuses"
"$CLI" lab blocked demo 2>/dev/null; is "outside herdr" "$?" 1
for args in "done demo" "blocked" "blocked Bad!" "working demo --then idle" "working demo --then" "working demo --after" "working demo --then done --after 3"; do
  # shellcheck disable=SC2086 # split on purpose
  HERDR_ENV=1 HERDR_PANE_ID=w1:p1 perl -e 'alarm 5; exec @ARGV' "$CLI" lab $args >/dev/null 2>&1
  is "wrong usage: $args" "$?" 2
done

echo "── shell commands"
pairs="hs:sessions hw:workspaces ht:tabs hp:panes ha:agents haa:agents-all hgo:goto hlab:lab-agent hhelp:help"
for shell in zsh fish; do
  case $shell in
    zsh) load="source '$ROOT/.config/zsh/conf.d/herdr.zsh'"; sh=(zsh -fc) ;;
    fish) load="source '$ROOT/.config/fish/conf.d/herdr.fish'"; sh=(fish --no-config -c) ;;
  esac
  for pair in $pairs; do
    short="$("${sh[@]}" "$load; eval '${pair%:*} --help'")"
    long="$("${sh[@]}" "$load; herdr-${pair#*:} --help")"
    if [[ -n $long && $short == "$long" ]]; then pass "$shell: ${pair%:*} = herdr-${pair#*:}"; else flunk "$shell: ${pair%:*}"; fi
  done
  : > "$FIX/calls"
  is "$shell: loading twice is quiet" "$("${sh[@]}" "$load; $load" 2>&1)" ""
  is "$shell: loading never calls herdr" "$(calls)" ""
  has "$shell: arguments with spaces" "$("${sh[@]}" "$load; herdr-agents 'a b'" 2>&1)" "named 'a b'"
done
out="$(zsh -fc "alias hs='echo mine'; ha() { echo mine }; source '$ROOT/.config/zsh/conf.d/herdr.zsh'; eval hs; eval ha")"
is "zsh: existing alias and function are kept" "$out" $'mine\nmine'
out="$(fish --no-config -c "function hs; echo mine; end; source '$ROOT/.config/fish/conf.d/herdr.fish'; hs")"
is "fish: existing function is kept" "$out" mine
is "native herdr is not replaced" "$(zsh -fc "source '$ROOT/.config/zsh/conf.d/herdr.zsh'; whence -w herdr")" "herdr: command"
help="$("$CLI" help)"
for pair in $pairs; do has "help lists ${pair%:*}" "$help" "herdr-${pair#*:}"; done

printf '\n'
((failures == 0)) || { echo "$failures herdr CLI test(s) failed"; exit 1; }
echo "Herdr CLI tests passed (fake herdr)"
