#!/usr/bin/env bash
# ls, ll, la, lla and llt must hand a folder to eza, in zsh and fish. The fake eza
# treats --icons like the real one: a bare --icons takes the next word as its value.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)" || exit 1
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/my folder"
cat > "$tmp/bin/eza" <<'STUB'
#!/bin/sh
previous=
for arg; do
  case $arg in
    -*) ;;
    *) [ "$previous" = --icons ] && { echo "invalid value '$arg' for '--icons [<WHEN>]'" >&2; exit 2; }
       echo "path: $arg" ;;
  esac
  previous=$arg
done
STUB
chmod +x "$tmp/bin/eza"
export PATH="$tmp/bin:$PATH" HOME="$tmp" folder="$tmp/my folder"

failed=0
for name in ls ll la lla llt; do
  zsh_out="$(zsh -fc 'source .config/zsh/conf.d/aliases.zsh; eval "$1 \"\$folder\""' zsh "$name" 2>&1)" || true
  fish_out="$(fish --no-config -i -c "source .config/fish/conf.d/tools-eza.fish; $name \$folder" 2>&1)" || true
  [[ $zsh_out == "path: $folder" ]] || { echo "zsh $name: $zsh_out"; failed=1; }
  [[ $fish_out == "path: $folder" ]] || { echo "fish $name: $fish_out"; failed=1; }
done
((failed == 0)) || exit 1
echo 'eza alias checks passed'
