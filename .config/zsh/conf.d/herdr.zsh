# $ZDOTDIR/conf.d/herdr.zsh
# Readable herdr commands: definitions only, herdr itself runs when you use one.
# All logic is in ~/.config/herdr/cli.sh (docs: README.md in the repo's .config/herdr).
# The path is taken from this file, so sourcing a copy in a git worktree tests that copy.
_HERDR_CLI="${${(%):-%x}:A:h:h:h}/herdr/cli.sh"

herdr-sessions()   { "$_HERDR_CLI" sessions "$@" }
herdr-workspaces() { "$_HERDR_CLI" workspaces "$@" }
herdr-tabs()       { "$_HERDR_CLI" tabs "$@" }
herdr-panes()      { "$_HERDR_CLI" panes "$@" }
herdr-agents()     { "$_HERDR_CLI" agents "$@" }
herdr-agents-all() { "$_HERDR_CLI" agents-all "$@" }
herdr-goto()       { "$_HERDR_CLI" goto "$@" }
herdr-lab-agent()  { "$_HERDR_CLI" lab "$@" }
herdr-pretty()     { "$_HERDR_CLI" pretty "$@" }
herdr-help()       { "$_HERDR_CLI" help "$@" }

# short name → command, unless that short name already means something else
_herdr_alias() {
  (( $+aliases[$1] || $+functions[$1] || $+builtins[$1] || $+commands[$1] )) || alias "$1=$2"
}
_herdr_alias hs    herdr-sessions
_herdr_alias hw    herdr-workspaces
_herdr_alias ht    herdr-tabs
_herdr_alias hp    herdr-panes
_herdr_alias ha    herdr-agents
_herdr_alias haa   herdr-agents-all
_herdr_alias hgo   herdr-goto
_herdr_alias hlab  herdr-lab-agent
_herdr_alias hhelp herdr-help
unfunction _herdr_alias
