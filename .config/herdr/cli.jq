# Turns herdr API snapshots into rows, and rows into an aligned table.
# Used only by cli.sh, which sets $kind, $format and the other variables.
# Input: [{session, snapshot, processes?}], or {sessions: […]} for the sessions table.

# herdr labels are free text: control characters would break the table or the terminal
def clean: tostring | gsub("\\p{Cc}"; " ");
def text: if . == null or . == "" then "-" else clean end;

# ── rows ──────────────────────────────────────────────────────────────────────

def rank: {blocked: 0, working: 1, done: 2, idle: 3}[. // ""] // 4;

def session_rows:
  .sessions | map({
    session: .name,
    status: (if .running then "running" else "stopped" end),
    default: (.default // false),
    directory: .session_dir
  });

def pane_rows($all):
  map(.session as $session | (.processes // {}) as $processes | .snapshot
    | (.workspaces // [] | map({key: .workspace_id, value: .}) | from_entries) as $ws
    | (.tabs // [] | map({key: .tab_id, value: .}) | from_entries) as $tabs
    | (.agents // [] | map({key: .pane_id, value: .}) | from_entries) as $agents
    | .panes // [] | map(
        . as $pane | $agents[.pane_id // ""] as $agent | select($all or $agent != null)
        | {
            session: $session,
            workspace_id, workspace: ($ws[.workspace_id // ""].label // .workspace_id),
            tab_id, tab: ($tabs[.tab_id // ""].label // .tab_id),
            pane_id, pane: .label,
            agent: ($agent | .name // .display_agent // .agent),
            kind: $agent.agent,
            status: $agent.agent_status,
            process: $processes[.pane_id // ""],
            directory: ($pane.foreground_cwd // $pane.cwd)
          })
  ) | add // [];

def rows:
  if $kind == "sessions" then session_rows
  elif $kind == "workspaces" then
    map(.session as $session | .snapshot
      | ([.agents // [] | .[].workspace_id]) as $with_agents
      | .workspaces // [] | map({
          session: $session, workspace_id, workspace: (.label // .workspace_id),
          tabs: .tab_count, panes: .pane_count,
          status: (if .workspace_id | IN($with_agents[]) then .agent_status else null end)
        })) | add // []
  elif $kind == "tabs" then
    map(.session as $session | .snapshot
      | ([.agents // [] | .[].tab_id]) as $with_agents
      | (.workspaces // [] | map({key: .workspace_id, value: .label}) | from_entries) as $ws
      | .tabs // [] | map({
          session: $session, workspace_id, workspace: ($ws[.workspace_id // ""] // .workspace_id),
          tab_id, tab: (.label // .tab_id), panes: .pane_count,
          status: (if .tab_id | IN($with_agents[]) then .agent_status else null end)
        })) | add // []
  elif $kind == "agents" then
    pane_rows(false) | map(del(.process, .pane))
    | map(select($states == [] or (.status | IN($states[])))) | sort_by(.status | rank)
  elif $kind == "goto" then pane_rows(true) | map(del(.process)) | sort_by(.status | rank)
  else pane_rows(true) end;

# ── table ─────────────────────────────────────────────────────────────────────

# symbols below U+2E80 that terminals draw as wide emoji (✅ ⚡ ⭐ …)
def wide_symbols: [
  8986, 8987, 9193, 9194, 9195, 9196, 9200, 9203, 9725, 9726, 9748, 9749, 9800, 9801, 9802,
  9803, 9804, 9805, 9806, 9807, 9808, 9809, 9810, 9811, 9855, 9875, 9889, 9898, 9899, 9917,
  9918, 9924, 9925, 9934, 9940, 9962, 9970, 9971, 9973, 9978, 9981, 9989, 9994, 9995, 10024,
  10060, 10062, 10067, 10068, 10069, 10071, 10133, 10134, 10135, 10160, 10175, 11035, 11036,
  11088, 11093
];
# terminal cells used by one codepoint: 0 for combining marks, 2 for CJK and emoji
def cells:
  if (. >= 768 and . <= 879) or (. >= 8203 and . <= 8207) or (. >= 8400 and . <= 8447)
    or (. >= 65024 and . <= 65039) then 0
  elif (. >= 4352 and . <= 4447) or (. >= 11904 and . <= 42191) or (. >= 44032 and . <= 55203)
    or (. >= 63744 and . <= 64255) or (. >= 65072 and . <= 65135) or (. >= 65280 and . <= 65376)
    or (. >= 65504 and . <= 65510) or (. >= 127744 and . <= 128591) or (. >= 128640 and . <= 128767)
    or (. >= 128992 and . <= 129003) or (. >= 9000 and . <= 11100 and IN(wide_symbols[]))
    or (. >= 129280 and . <= 129791) or (. >= 131072 and . <= 262141) then 2
  else 1 end;
def width: [explode[] | cells] | add // 0;

# longest start of a codepoint array that fits $max cells
def fit($max): reduce .[] as $c ({w: 0, out: [], stop: false};
  if .stop or .w + ($c | cells) > $max then .stop = true
  else .w += ($c | cells) | .out += [$c] end) | .out;
def cut($max; $keep_end):
  if width <= $max then .
  elif $keep_end then "…" + (explode | reverse | fit($max - 1) | reverse | implode)
  else (explode | fit($max - 1) | implode) + "…" end;

def tilde: if $full then . elif . == $home then "~"
  elif startswith($home + "/") then "~" + .[($home | length):] else . end;

def agent_name: if .agent == null then "-" elif .kind == null or .agent == .kind then .agent
  else "\(.agent) (\(.kind))" end;

# [header, value]; the order here is the column order
def columns:
  if $kind == "sessions" then [["SESSION", .session], ["STATUS", .status], ["DIRECTORY", .directory]]
  elif $kind == "workspaces" then [["SESSION", .session], ["WORKSPACE", .workspace],
    ["TABS", .tabs], ["PANES", .panes], ["AGENT STATUS", .status]]
  elif $kind == "tabs" then [["SESSION", .session], ["WORKSPACE", .workspace], ["TAB", .tab],
    ["PANES", .panes], ["AGENT STATUS", .status]]
  else [["SESSION", .session], ["WORKSPACE", .workspace], ["TAB", .tab],
    ["PANE", ([.pane_id, .pane] | map(select(. != null and . != "")) | join(" "))]]
    + (if $kind == "panes" then [["PROCESS", .process]]
       else [["AGENT", agent_name], ["STATUS", .status]] end)
    + [["DIRECTORY", .directory]] end;

def paint($header):
  if $header == "STATUS" or $header == "AGENT STATUS" then
    ({blocked: "31", working: "33", done: "36", idle: "32", running: "32", stopped: "2"}[
      . | sub(" +$"; "")] // null) as $code
    | if $code then "\u001b[\($code)m\(.)\u001b[0m" else . end
  else . end;

def table:
  map(columns | map([.[0], (if .[0] == "DIRECTORY" and .[1] != null then .[1] | clean | tilde
                            else .[1] | text end)])) as $rows
  | ($rows[0] | map(.[0])) as $headers
  | [range($headers | length) as $i | [$headers[$i], $rows[][$i][1]] | map(width) | max] as $natural
  # too wide for the terminal: shorten the free-text columns, the directory first
  | (reduce (["DIRECTORY", "WORKSPACE", "TAB", "PANE", "AGENT", "PROCESS"][] as $h
        | $headers | index($h) // empty) as $i
      ($natural;
        ((add + 2 * (length - 1)) - $max_width) as $excess
        | if $max_width > 0 and $excess > 0
          then .[$i] = ([.[$i] - $excess, ([.[$i], ([($headers[$i] | length), 8] | max)] | min)] | max) else . end)) as $widths
  # still too wide: leave the directory out, so that names and ids stay readable
  | (if $max_width > 0 and $headers[-1] == "DIRECTORY"
        and ($widths | add + 2 * (length - 1)) > $max_width
     then ($headers | length) - 1 else ($headers | length) end) as $count
  | ([$headers] + ($rows | map(map(.[1])))) | to_entries[] | .key as $line
  | .value[:$count] | to_entries
  | map(.key as $i | .value | cut($widths[$i]; $headers[$i] == "DIRECTORY")
      | if $i < $count - 1 then . + " " * ($widths[$i] - width) else . end
      | if $color and $line > 0 then paint($headers[$i]) else . end)
  | join("  ") | sub(" +$"; "")
  | if $color and $line == 0 then "\u001b[1m\(.)\u001b[0m" else . end
  # the picker needs the row number back
  | if $format == "numbered" then "\($line - 1)\t\(.)" else . end;

rows | if $format == "json" then . elif length == 0 then empty else table end
