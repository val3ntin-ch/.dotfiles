# Only literal assignments. Never source project files or prompt in a pane.
typeset -gA _dotenv_previous _dotenv_kind

_dotenv_restore() {
  emulate -L zsh
  unsetopt xtrace
  local key
  for key in ${(k)_dotenv_kind}; do
    case $_dotenv_kind[$key] in
      absent) unset "$key" ;;
      scalar) typeset -g +x "$key=${_dotenv_previous[$key]}" ;;
      *) typeset -gx "$key=${_dotenv_previous[$key]}" ;;
    esac
  done
  _dotenv_kind=()
  _dotenv_previous=()
}

_dotenv_load() {
  emulate -L zsh
  setopt extendedglob pipefail
  unsetopt xtrace
  local mode=$1 dir=${PWD:A} content digest state tmp line key value kind
  local -A vars
  _dotenv_restore
  [[ -f .env && ! -L .env ]] || return 1
  zmodload zsh/stat || return 1
  local -A info
  zstat -H info .env || return 1
  (( info[size] <= 1048576 )) || return 1
  # Read once. Hash the exact snapshot we parse, including trailing newlines.
  content=$(command \cat .env && print -rn .) || return 1
  content=${content%.}
  local -a hash=(shasum -a 256)
  (( $+commands[shasum] )) || hash=(sha256sum)
  digest=$(print -rn -- "$dir"$'\0'"$content" | command "$hash[@]") || return 1
  digest=${digest%% *}
  [[ ${#digest} == 64 && $digest == [0-9a-f]## ]] || return 1
  state="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/dotenv/$digest"
  if [[ $mode == auto ]]; then
    case "$(command \cat "$state" 2>/dev/null)" in
      allow) ;;
      deny) return 0 ;;
      *) print -r -- 'dotenv: review .env before running dotenv allow or dotenv deny'; return 0 ;;
    esac
  fi
  if [[ $mode != deny ]]; then
    for line in "${(@f)content}"; do
      line=${line%$'\r'}
      line=${line##[[:blank:]]#}
      [[ -z $line || $line == \#* ]] && continue
      line=${line#export[[:blank:]]##}
      [[ $line == [A-Z][A-Z0-9_]#=* ]] || return 1
      key=${line%%=*}
      value=${line#*=}
      case $key in
        HISTFILE|HISTSIZE|SAVEHIST|TMPDIR|TMPPREFIX|HOME|PATH|SHELL|PWD|OLDPWD|IFS|ENV|BASH_ENV|ZDOTDIR|FPATH|CDPATH|PS[0-9]|PROMPT*|RPROMPT*|LD_*|DYLD_*|XDG_*|GIT_*|PERL*|ZSH_*) return 1 ;;
      esac
      kind=${parameters[$key]-absent}
      [[ $kind == absent || $kind == scalar || $kind == scalar-export ]] || return 1
      [[ $value != *$'\0'* ]] || return 1
      if [[ $value == \"*\" || $value == \'*\' ]]; then
        value=${value[2,-2]}
      fi
      vars[$key]=$value
    done
  fi
  if [[ $mode == allow || $mode == deny ]]; then
    mkdir -p "${state:h}" || return 1
    tmp=$(mktemp "$state.XXXXXXXX") || return 1
    { print -r -- "$mode" > "$tmp" && mv -f "$tmp" "$state" } || {
      rm -f "$tmp"
      return 1
    }
  fi
  for key in "${(@k)vars}"; do
    _dotenv_kind[$key]=${parameters[$key]-absent}
    _dotenv_previous[$key]=${(P)key}
    typeset -gx "$key=${vars[$key]}" || { _dotenv_restore; return 1; }
  done
  return 0
}

dotenv() {
  case "$#:${1-}" in
    0:|1:allow|1:deny) _dotenv_load "${1:-once}" || {
      print -u2 'dotenv: cannot load .env. Check file, assignments and cache permissions.'
      return 1
    } ;;
    *) print -u2 'usage: dotenv [allow|deny]'; return 2 ;;
  esac
}

_dotenv_hook() {
  if [[ -f .env && ! -L .env ]]; then
    _dotenv_load auto || print -u2 'dotenv: failed to load .env'
  else
    _dotenv_restore
  fi
  return 0
}

autoload -U add-zsh-hook
add-zsh-hook chpwd _dotenv_hook
