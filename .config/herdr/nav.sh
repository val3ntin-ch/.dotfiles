#!/bin/sh
# Ctrl+h/j/k/l from herdr: if the focused pane runs nvim/vim, pass the key
# to it (its keymap moves between splits and returns to herdr at the edge);
# otherwise move herdr pane focus. Bound in config.toml as [[keys.command]].
# Usage: nav.sh h|j|k|l
key=$1
case $key in
  h) dir=left ;; j) dir=down ;; k) dir=up ;; l) dir=right ;;
  *) exit 2 ;;
esac

pane=$(herdr pane list | jq -r '[.result.panes[] | select(.focused)][0].pane_id // empty')
[ -n "$pane" ] || exit 0

if herdr pane process-info --pane "$pane" |
  jq -e '[.result.process_info.foreground_processes[].name] | any(test("^n?vim$"))' >/dev/null; then
  herdr pane send-keys "$pane" "ctrl+$key"
else
  herdr pane focus --pane "$pane" --direction "$dir"
fi
