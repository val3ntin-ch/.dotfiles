function gclone -d "git clone then cd into repo (supports user/repo shorthand)"
    if test (count $argv) -eq 0
        echo "usage: gclone <url|user/repo> [dir]"
        return 1
    end
    set -l url $argv[1]
    if not string match -qr '://' -- "$url"; and not string match -qr '^git@' -- "$url"
        set url "https://github.com/$url"
    end
    set -l pathpart (string replace -r '^git@(?:\[[^]]+\]|[^/:]+):' '' -- "$url")
    set -l dir (basename -- (string replace -r '/+$' '' -- "$pathpart") | string replace -r '\.git$' '')
    set -q argv[2]; and set dir "$argv[2]"
    git clone -- "$url" "$dir"; and cd -- "$dir"
end
