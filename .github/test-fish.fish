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
    contains -- "$argv[3]" https://github.com/org/project.git https://github.com/org/project.git/ git@host:project.git git@host:org/project.git 'git@[::1]:project.git'; or return 1
    mkdir -- "$argv[4]"
end
# Reproduce the interactive alias. Machine-readable paths must bypass it.
alias fd 'command fd --color=always'
printf '%s\n' '#!/bin/sh' 'set -eu' \
    'test "$1" = --color=never && test "$2" = --type && test "$3" = "$EXPECTED_TYPE" || exit 1' \
    'shift 3' 'test "$1 $2 $3 $4 $5 $6" = "--hidden --follow --exclude .git --exclude node_modules"' \
    'shift 6' 'if [ "$EXPECTED_TYPE" = d ]; then test "$1 $2" = "--exclude .cache"; shift 2; fi' \
    'test "$#" = 3' 'test "$1" = --' 'test "$2" = .' 'echo "$3"' > fd
chmod +x fd; or exit 1
set -gx PATH "$fixture" $PATH
function fzf
    if set -q CANCEL
        cat >/dev/null
        touch fzf-called
        return $CANCEL
    end
    string match -q -- '--preview=* -- {}' $argv; or return 1
    cat
end
function record_editor
    touch editor-called
end
function eza
    set -q FAIL_EZA; and return 1
    echo listed > listed
    return 0
end
function ls
    test "$argv[1]" = -la; or return 1
    echo listed > fallback
end
function verify --inherit-variable root
    set -l here (pwd -P)
    if cl missing-directory 2>/dev/null
        return 1
    end
    test ! -e fallback; and test ! -e listed; and test (pwd -P) = "$here"; or return 1
    cl; or return 1
    test -f listed; or return 1
    rm listed
    set -g FAIL_EZA 1
    cl; or return 1
    set -e FAIL_EZA
    test -f fallback; or return 1
    test (pwd -P) = "$here"; or return 1
    set -lx EXPECTED_TYPE d
    fcd; or return 1
    test (pwd -P) = "$here"; or return 1
    set -gx EDITOR echo
    set EXPECTED_TYPE f
    test (fe) = .; or return 1
    for prefix in -dir +dir
        mkdir -- "$prefix"; or return 1
        set EXPECTED_TYPE f
        test (fe "$prefix") = "./$prefix"; or return 1
        set EXPECTED_TYPE d
        fcd "$prefix"; or return 1
        test (pwd -P) = "$here/$prefix"; or return 1
        cd ..; or return 1
    end
    gclone https://github.com/org/project.git/; or return 1
    test (pwd -P) = "$here/project"; or return 1
    cd ..; or return 1
    rmdir project; or return 1
    for remote in git@host:project.git git@host:org/project.git 'git@[::1]:project.git'
        gclone "$remote"; or return 1
        test (pwd -P) = "$here/project"; or return 1
        cd ..; or return 1
        rmdir project; or return 1
    end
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
    set EXPECTED_TYPE f
    test (fe 'custom file') = 'custom file'; or return 1
    set -gx EDITOR record_editor
    for rc in 0 130
        set -gx CANCEL $rc
        set EXPECTED_TYPE d
        if fcd ..
            return 1
        end
        test (pwd -P) = "$here/custom dir"; and test -f fzf-called; or return 1
        rm fzf-called; or return 1
        set EXPECTED_TYPE f
        if fe
            return 1
        end
        test -f fzf-called; and test ! -e editor-called; or return 1
        rm fzf-called; or return 1
    end
    set -e CANCEL
    set -gx EDITOR echo
    if mkenv
        return 1
    end
    test ! -e .env; or return 1
    echo first > .env.example
    mkdir existing; or return 1
    if mkenv .env.example existing
        return 1
    end
    rmdir existing; or return 1
    mkenv; or return 1
    echo second > .env.example
    if mkenv
        return 1
    end
    test (cat .env) = first; or return 1
    echo hello > "source file"
    chmod 644 "source file"; or return 1
    umask 022
    set -l previous (umask)
    mkenv "source file" "my env"; or return 1
    python3 -I -c 'import os, stat; assert stat.S_IMODE(os.stat("my env").st_mode) == 0o600'; or return 1
    test (umask) = "$previous"; or return 1
    test (cat "my env") = hello; or return 1
    # Force a collision after the pre-check, then a short write before publication.
    set -lx REAL_PYTHON (command -s python3)
    printf '%s\n' '#!/bin/sh' 'if [ "$5" = collision ]; then echo keep > collision; fi' 'exec "$REAL_PYTHON" "$@"' > "$here/python3"
    chmod +x "$here/python3"; or return 1
    if mkenv .env.example collision 2>/dev/null
        return 1
    end
    test (cat collision) = keep; or return 1
    rm "$here/python3"
    set -l code (string collect < "$root/.config/fish/functions/mkenv.fish")
    string replace 'shutil.copyfileobj(source, target)' 'target.write(b"partial"); raise OSError("fixture")' -- "$code" > fault.fish; or return 1
    fish --no-config --no-execute fault.fish; or return 1
    if fish --no-config -c 'source fault.fish; and mkenv .env.example retry' 2>fault.err
        return 1
    end
    grep -qx "mkenv: fixture" fault.err; or return 1
    test ! -e retry; or return 1
    test (count .env.mkenv-*) -eq 0; or return 1
    for sig in SIGTERM SIGHUP
        string replace 'shutil.copyfileobj(source, target)' "target.write(b\"partial\"); target.flush(); os.kill(os.getpid(), signal.$sig)" -- "$code" > interrupted.fish; or return 1
        if fish --no-config -c 'source interrupted.fish; and mkenv .env.example retry' 2>interrupt.err
            return 1
        end
        grep -qx "mkenv: interrupted by $sig" interrupt.err; or return 1
        test ! -e retry; and test (count .env.mkenv-*) -eq 0; or return 1
    end
    mkenv .env.example retry; or return 1
    # Race two independent creators. Exactly one may claim success.
    for i in 1 2
        fish --no-config -c 'source "$argv[1]"; mkenv .env.example raced' "$root/.config/fish/functions/mkenv.fish" > "log$i" &
    end
    wait
    test (count (grep -h '^created ' log1 log2)) = 1; or return 1
    test (cat raced) = second; or return 1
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
