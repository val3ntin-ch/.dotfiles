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
    # Stage beside the destination, then publish atomically without overwriting.
    command python3 -I -c '
import os, shutil, signal, sys, tempfile
def interrupted(signum, frame):
    print(f"mkenv: interrupted by {signal.Signals(signum).name}", file=sys.stderr)
    raise SystemExit(128 + signum)
for sig in (signal.SIGTERM, signal.SIGHUP):
    signal.signal(sig, interrupted)
src, dst = sys.argv[1:]
try:
    with open(src, "rb") as source:
        with tempfile.NamedTemporaryFile(dir=os.path.dirname(dst) or ".", prefix=".env.mkenv-") as target:
            shutil.copyfileobj(source, target)
            target.flush()
            os.fsync(target.fileno())
            os.link(target.name, dst)
except OSError as exc:
    sys.exit(f"mkenv: {exc}")
' "$src" "$dst"; or return 1
    echo "created $dst from $src"
end
