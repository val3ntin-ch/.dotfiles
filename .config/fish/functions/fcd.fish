function fcd -d "Fuzzy cd: pick directory with fzf"
    set -l root .
    set -q argv[1]; and set root "$argv[1]"
    set -l dir (command fd --color=never --type d --hidden --follow \
        --exclude .git --exclude node_modules --exclude .cache \
        -- . "$root" 2>/dev/null \
        | fzf \
            --preview='eza --icons=always --tree --level=2 --color=always -- {}' \
            --preview-window='right:50%' \
            --prompt='cd ❯ ')
    test -n "$dir"; and cd -- "$dir"
end
