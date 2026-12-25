# ~/.config/fish/conf.d/herdr.fish
# Mirrors zsh version: .config/zsh/conf.d/herdr.zsh. All logic is in herdr/cli.sh.
set -g _herdr_cli (path resolve (status filename) | path dirname | path dirname | path dirname)/herdr/cli.sh

function herdr-sessions -d "Herdr sessions as a table"; $_herdr_cli sessions $argv; end
function herdr-workspaces -d "Herdr workspaces as a table"; $_herdr_cli workspaces $argv; end
function herdr-tabs -d "Herdr tabs as a table"; $_herdr_cli tabs $argv; end
function herdr-panes -d "Herdr panes as a table"; $_herdr_cli panes $argv; end
function herdr-agents -d "Herdr agents as a table"; $_herdr_cli agents $argv; end
function herdr-agents-all -d "Agents of every running herdr session"; $_herdr_cli agents-all $argv; end
function herdr-goto -d "Pick a herdr pane or agent and go there"; $_herdr_cli goto $argv; end
function herdr-lab-agent -d "Simulated herdr agent for practice"; $_herdr_cli lab $argv; end
function herdr-pretty -d "Native herdr list commands as tables"; $_herdr_cli pretty $argv; end
function herdr-help -d "Herdr command and key cheatsheet"; $_herdr_cli help $argv; end

# short name → command, unless that short name already means something else
for pair in hs:sessions hw:workspaces ht:tabs hp:panes ha:agents haa:agents-all hgo:goto hlab:lab-agent hhelp:help
    set -l names (string split : $pair)
    type -q $names[1]; or alias $names[1] herdr-$names[2]
end
