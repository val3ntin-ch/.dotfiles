# Run inside a temporary working directory without contacting GitHub.
set -l root (pwd)
for name in cl fcd fe gclone mkenv
    source "$root/.config/fish/functions/$name.fish"; or exit 1
end
set -l fixture (mktemp -d); or exit 1
cd "$fixture"; or exit 1
function git
    test (count $argv) -eq 4; or return 1
    test "$argv[1]" = clone; and test "$argv[2]" = --; or return 1
    test "$argv[3]" = https://github.com/org/project.git; or return 1
    mkdir -- "$argv[4]"
end
function fd
    test "$argv[-2]" = .; and echo "$argv[-1]"
end
function fzf
    cat
end
function eza
    return 0
end
function verify
    set -l here (pwd -P)
    gclone org/project.git; or return 1
    test (pwd -P) = "$here/project"; or return 1
    cd ..; or return 1
    gclone org/project.git 'custom dir'; or return 1
    test (pwd -P) = "$here/custom dir"; or return 1
    cd ..; or return 1
    cl 'custom dir'; or return 1
    test (pwd -P) = "$here/custom dir"; or return 1
    cd ..; or return 1
    fcd 'custom dir'; or return 1
    test (pwd -P) = "$here/custom dir"; or return 1
    set -gx EDITOR echo
    test (fe 'custom file') = 'custom file'; or return 1
    echo first > .env.example
    mkenv; or return 1
    echo second > .env.example
    if mkenv
        return 1
    end
    test (cat .env) = first; or return 1
    ln -s missing other
    if mkenv .env.example other
        return 1
    end
    test ! -e missing
end
verify
set -l result $status
cd "$root"; or exit 1
rm -rf -- "$fixture"
exit $result
