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
    cp -n -- "$src" "$dst"; and echo "created $dst from $src"
end
