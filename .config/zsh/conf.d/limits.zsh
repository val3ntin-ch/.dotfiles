# Neovim and Metro can exhaust macOS's default 256 file descriptors.
() {
  local soft=$(ulimit -Sn) hard=$(ulimit -Hn) target=8192
  [[ $soft == unlimited ]] && return 0
  if [[ $hard != unlimited ]] && (( hard < target )); then target=$hard; fi
  if (( soft < target )); then ulimit -Sn "$target" 2>/dev/null || true; fi
}
