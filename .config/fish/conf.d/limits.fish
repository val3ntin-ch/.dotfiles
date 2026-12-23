# Match interactive Zsh without lowering an existing limit.
if status is-interactive
    set -l soft (ulimit -Sn)
    set -l hard (ulimit -Hn)
    set -l target 8192
    if test "$hard" != unlimited; and test "$hard" -lt $target
        set target $hard
    end
    if test "$soft" != unlimited; and test "$soft" -lt $target
        ulimit -Sn $target 2>/dev/null; or true
    end
end
