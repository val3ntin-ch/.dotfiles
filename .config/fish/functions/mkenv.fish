function mkenv -d "Create .env from .env.example"
    set -l src .env.example
    set -l dst .env
    set -q argv[1]; and set src "$argv[1]"
    set -q argv[2]; and set dst "$argv[2]"
    if not test -f $src
        echo "no $src found"
        return 1
    end
    if test -e "$dst"; or test -L "$dst"
        echo "$dst already exists, not overwriting"
        return 1
    end
    # Exclusive creation also rejects destinations added after the check.
    # Restrict the new file from creation without changing the caller's umask.
    command fish --no-config -c 'umask 077; and command cat < "$argv[1]" >? "$argv[2]"' -- "$src" "$dst"; or return 1
    echo "created $dst from $src"
end
