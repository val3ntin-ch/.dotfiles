function cl -d "cd then eza"
    set -l dest .
    set -q argv[1]; and set dest "$argv[1]"
    cd -- "$dest"; or return 1
    eza --icons=always --group-directories-first --color=always -la --git --time-style=relative 2>/dev/null
    or ls -la
end
