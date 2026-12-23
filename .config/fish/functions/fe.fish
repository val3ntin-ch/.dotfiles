function fe -d "Fuzzy find file, open in \$EDITOR"
    set -l root .
    set -q argv[1]; and set root "$argv[1]"
    set -l file (command fd --color=never --type f --hidden --follow \
        --exclude .git --exclude node_modules \
        -- . "$root" 2>/dev/null \
        | fzf \
            --preview='bat --color=always --style=numbers,changes --line-range=:80 -- {}' \
            --preview-window='right:55%' \
            --prompt='edit ❯ ')
    test -n "$file"; or return 1
    string match -qr '^[+-]' -- "$file"; and set file "./$file"
    $EDITOR "$file"
end
