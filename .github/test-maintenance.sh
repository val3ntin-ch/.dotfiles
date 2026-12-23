#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/fixture" XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/fixture/.config"
export XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data" PATH="$tmp/bin:$PATH"
export DOTFILES="$PWD" NVIM_LOG_FILE="$tmp/nvim.log"
unset GIT_CONFIG_GLOBAL
# The container runs as root, and the fixture HOME hides the runner's Git config.
# Restrict trust to this checkout and this test process tree.
if [[ ${GITHUB_ACTIONS:-} == true && ${GITHUB_WORKSPACE:-} == "$PWD" && $EUID == 0 ]]; then
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0="$PWD"
fi
mkdir -p "$HOME"/{a,b,.config/git,.config/nvim} "$tmp/bin" "$XDG_CACHE_HOME/zsh"
source lib/install-common.sh

# A prior backup and repeated real conflicts must all survive.
echo original > "$HOME/.config/git/ignore"
echo previous > "$HOME/.config/git/ignore.bak"
echo editor > "$HOME/.config/nvim/init.lua"
stow_dotfiles
[[ -L "$HOME/.config/git/ignore" ]]
rm "$HOME/.config/git/ignore"
echo second > "$HOME/.config/git/ignore"
stow_dotfiles
grep -qx previous "$HOME/.config/git/ignore.bak"
grep -qx original "$HOME"/.config/git/ignore.backup.*/ignore
grep -qx second "$HOME"/.config/git/ignore.backup.*/ignore
grep -qx editor "$HOME"/.config/nvim.backup.*/nvim/init.lua
ln -s "$tmp" "$HOME/external"
if backup_conflict "$HOME/external/bin" "$DOTFILES" "$HOME"; then exit 1; fi
[[ -d "$tmp/bin" ]]
private="$HOME/.config/git/config.local"
git config --file "$private" user.email test@example.org
if git_identity_ready; then exit 1; fi
git config --file "$private" user.name 'Your Name'
if git_identity_ready; then exit 1; fi
git config --file "$private" user.name Tester
git_identity_ready
grep -qx 'clipboard-read = ask' .config/ghostty/config
cat > "$tmp/bin/ya" <<'STUB'
#!/bin/sh
echo "$*" > "$HOME/yazi-call"
exit 5
STUB
cat > "$tmp/bin/herdr" <<'STUB'
#!/bin/sh
case "$2" in
  list) echo '{"result":{"panes":[{"focused":true,"pane_id":"p"}]}}' ;;
  process-info) printf '{"result":{"process_info":{"foreground_processes":[{"name":"%s"}]}}}' "$APP" ;;
  *) echo "$*" > "$HOME/pane-call" ;;
esac
STUB
chmod +x "$tmp/bin/"*
for app in nvim zsh; do
  APP=$app sh .config/herdr/nav.sh h
  if [[ $app == nvim ]]; then
    grep -qx 'pane send-keys p ctrl+h' "$HOME/pane-call"
  else
    grep -qx 'pane focus --pane p --direction left' "$HOME/pane-call"
  fi
done
if yazi_plugins; then exit 1; fi
grep -qx 'pkg upgrade' "$HOME/yazi-call"
rm "$HOME/yazi-call"
fish --no-config -c '
  source .config/fish/functions/hdev.fish
  source .config/fish/functions/yaziupdate.fish
  hdev -a "codex; true"
  test $status -eq 2; or exit 1
  yaziupdate
  test $status -eq 5
'
grep -qx 'pkg upgrade' "$HOME/yazi-call"
rm "$HOME/yazi-call"
zsh -f .github/test-dotenv.zsh "$tmp"
grep -qx 'pkg upgrade' "$HOME/yazi-call"
nvim --headless -u NONE -i NONE -n -l .github/test-web-root.lua
# Run both aliases with a fake sudo. Never invoke the system binary.
cat > "$tmp/bin/sudo" <<'STUB'
#!/bin/sh
test "$SUDO_EDITOR" = nvim && test "$#" -eq 2 && test "$1" = -e && test "$2" = "test file"
STUB
chmod +x "$tmp/bin/sudo"
grep '^alias svim=' .config/zsh/conf.d/aliases.zsh > "$tmp/alias.zsh"
echo 'svim "test file"' >> "$tmp/alias.zsh"
zsh -f "$tmp/alias.zsh"
grep '^[ ]*alias svim ' .config/fish/conf.d/aliases.fish > "$tmp/alias.fish"
echo 'svim "test file"' >> "$tmp/alias.fish"
fish --no-config "$tmp/alias.fish"

# Missing or incomplete source must fail before any installer code can run.
mkdir -p "$tmp/broken/.github"
cp .github/check-linux-install.sh "$tmp/broken/.github/"
for mode in missing truncated; do
  if [[ $mode == truncated ]]; then echo 'touch "$HOME/unexpected"' > "$tmp/broken/installLinux.sh"; fi
  if (cd "$tmp" && bash "$tmp/broken/.github/check-linux-install.sh") >"$tmp/log" 2>&1; then exit 1; fi
  grep -Fxq 'Cannot extract installer token setup' "$tmp/log"
  [[ ! -e $HOME/unexpected ]]
done

# Test the installer with fake credentials before it can modify the system.
sed -n '1,/^# End token setup/p' installLinux.sh | sed '/^  IFS= read -r GITHUB_TOKEN/i\
  [[ -p /dev/fd/3 ]] || exit 1
' > "$tmp/token.sh"
cat >> "$tmp/token.sh" <<'PROBE'
echo ok >> "$HOME/continued"
if [[ ${NO_TOKEN:-} == yes ]]; then
  [[ -z "${GITHUB_TOKEN:-}" && $# == "$ARG_COUNT" && ${1:-preserved} == preserved ]]
else
  [[ $GITHUB_TOKEN == fixture-value && $# == 1 && $1 == preserved ]]
fi
[[ ! -e /dev/fd/3 ]]
PROBE
for invalid in $'fixture-value\r' $'fixture-value\ninjected'; do
  if GITHUB_TOKEN="$invalid" bash "$tmp/token.sh" preserved >"$tmp/stdout" 2>"$tmp/stderr"; then exit 1; fi
  [[ ! -s "$tmp/stdout" && ! -e "$HOME/continued" ]]
  [[ $(cat "$tmp/stderr") == 'Invalid GITHUB_TOKEN: CR and LF are not allowed' ]]
done
GITHUB_TOKEN=fixture-value bash "$tmp/token.sh" preserved
[[ -f "$HOME/continued" ]]

# Bound re-execution even if an inherited startup file sets the token again.
cat > "$tmp/startup" <<'ENV'
[[ ! -e "$HOME/sourced" ]] || exit 99
touch "$HOME/sourced"
export GITHUB_TOKEN=fixture-value
ENV
rm -f "$HOME/continued"
BASH_ENV="$tmp/startup" bash "$tmp/token.sh" preserved
[[ -f $HOME/sourced && $(cat "$HOME/continued") == ok ]]
(
  export NO_TOKEN=yes
  unset GITHUB_TOKEN
  for mode in unset empty; do
    if [[ $mode == empty ]]; then export GITHUB_TOKEN=''; fi
    ARG_COUNT=0 bash "$tmp/token.sh" 3<&-
    ARG_COUNT=1 bash "$tmp/token.sh" preserved 3<&-
  done
)

# Exercise the real metadata request with a fake API, stopping before any download.
sed -n '/^export -n GITHUB_TOKEN$/p; /^gh_fetch() {/,/^}/p' installLinux.sh > "$tmp/fetch.sh"
cat > "$tmp/bin/curl" <<'STUB'
#!/bin/sh
set -eu
test -z "${GITHUB_TOKEN+x}" || exit 1
if [ "$1" = -fsSL ]; then
  test "$#" = 4 && test "$2" = https://example.invalid/test && test "$3" = -o || exit 1
  touch "$HOME/downloaded"
  printf abc > "$4"
  exit 0
fi
case "$*" in *fixture-value*) exit 1;; esac
if [ "$EXPECT_AUTH" = yes ]; then
  test "$#" = 7
  test "$1 $2 $3 $4" = "-q -fsS -H @-"
  shift 4
  test -p /dev/fd/0
  read -r line
  test "$line" = "Authorization: Bearer fixture-value" || exit 1
else
  test "$#" = 5
  test "$1 $2" = "-q -fsS"
  shift 2
fi
test "$1" = -w
test "$2" = '\n%{http_code}'
test "$3" = https://api.github.com/repos/owner/repo/releases/latest
echo ok > "$HOME/request"
if [ "${CURL_FAIL:-}" = yes ]; then exit 22; fi
if [ -n "${DIGEST:-}" ]; then
  printf '{"assets":[{"name":"test","browser_download_url":"https://example.invalid/test","digest":"sha256:%s"}]}\n' "$DIGEST"
else
  echo '{"assets":[]}'
fi
echo "${HTTP_STATUS:-200}"
STUB
chmod +x "$tmp/bin/curl"
for mode in yes no; do
  export EXPECT_AUTH="$mode"
  rm -f "$HOME/request"
  (
    if [[ $mode == yes ]]; then export GITHUB_TOKEN=fixture-value; else unset GITHUB_TOKEN; fi
    # shellcheck disable=SC1090
    source "$tmp/fetch.sh"
    bash -c 'test -z "${GITHUB_TOKEN+x}"'
    unset HTTP_STATUS DIGEST CURL_FAIL
    if gh_fetch owner/repo test "$tmp/out" >/dev/null 2>"$tmp/error"; then exit 1; fi
    grep -q 'no release asset' "$tmp/error"
    if ! command -v sha256sum >/dev/null; then
      sha256sum() { shasum -a 256 -c - >/dev/null; }
    fi
    export DIGEST=ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
    [[ $(gh_fetch owner/repo test "$tmp/out") == test ]]
    [[ $(cat "$tmp/out") == abc ]]
    export DIGEST=${DIGEST%?}0
    if gh_fetch owner/repo test "$tmp/out" >/dev/null 2>"$tmp/error"; then exit 1; fi
    grep -q 'CHECKSUM MISMATCH' "$tmp/error"
    [[ ! -e $tmp/out ]]
    unset DIGEST
    grep -qx ok "$HOME/request"
    export HTTP_STATUS=301
    if gh_fetch owner/repo test "$tmp/out" >/dev/null 2>"$tmp/error"; then exit 1; fi
    grep -q 'GitHub API redirect' "$tmp/error"
    rm -f "$HOME/downloaded" "$HOME/request"
    export HTTP_STATUS=204
    if gh_fetch owner/repo test "$tmp/out" >/dev/null 2>"$tmp/error"; then exit 1; fi
    grep -q 'Release lookup failed for owner/repo (204)' "$tmp/error"
    [[ -e $HOME/request && ! -e $HOME/downloaded && ! -e $tmp/out ]]
    rm -f "$HOME/request"
    export CURL_FAIL=yes
    if gh_fetch owner/repo test "$tmp/out" >/dev/null 2>"$tmp/error"; then exit 1; fi
    [[ -e $HOME/request && ! -s $tmp/error && ! -e $HOME/downloaded && ! -e $tmp/out ]]
  )
done

cache="$XDG_CACHE_HOME/zsh/fixture-completion-completion.zsh"
sed -n '/^_cache_completion() {/,/^}/p' .config/zsh/conf.d/completions.zsh > "$tmp/cache.zsh"
cat > "$tmp/bin/fixture-completion" <<'STUB'
#!/bin/sh
echo call >> "$HOME/calls"
case "$CASE" in
  INT|TERM|HUP) echo 'export DOT_COMPLETION=partial'; kill -s "$CASE" "$PPID"; exit 0;;
  fail) echo 'export DOT_COMPLETION=broken'; exit 1;;
  empty) exit 0;;
  invalid) echo 'if then';;
  *) echo 'export DOT_COMPLETION=new';;
esac
STUB
chmod +x "$tmp/bin/fixture-completion"
for CASE in INT TERM HUP fail empty invalid mktemp mv valid; do
  export CASE
  rm -f "$cache.failed" "$HOME/calls" "$HOME/stub-calls"
  echo 'export DOT_COMPLETION=good' > "$cache"
  touch -t 200101010101 "$cache"
  expected=good
  if [[ $CASE == valid ]]; then expected=new; fi
  if [[ $CASE == mktemp || $CASE == mv ]]; then
    printf '#!/bin/sh\necho call >> "$HOME/stub-calls"\nexit 1\n' > "$tmp/bin/$CASE"
    chmod +x "$tmp/bin/$CASE"
  fi
  for _ in 1 2; do
    zsh -fc 'source "$1"; _cache_completion fixture-completion; [[ $DOT_COMPLETION == "$2" ]]' -- "$tmp/cache.zsh" "$expected"
  done
  if [[ $CASE != valid ]]; then [[ -f $cache.failed ]]; fi
  if [[ $CASE != mktemp ]]; then [[ $(grep -c call "$HOME/calls") == 1 ]]; fi
  if [[ $CASE == mktemp || $CASE == mv ]]; then
    [[ $(grep -c call "$HOME/stub-calls") == 1 ]]
    rm -f "$tmp/bin/$CASE"
  fi
  grep -qx "export DOT_COMPLETION=$expected" "$cache"
  if compgen -G "$cache.????????" >/dev/null; then exit 1; fi
done
# A newly created but empty cache still needs a refresh.
touch -t 200201010101 "$tmp/bin/fixture-completion"
: > "$cache"
export CASE=valid
zsh -fc 'source "$1"; _cache_completion fixture-completion; [[ $DOT_COMPLETION == new ]]' -- "$tmp/cache.zsh"
grep -qx 'export DOT_COMPLETION=new' "$cache"
rm -f "$cache" "$HOME/calls"
export CASE=fail
for _ in 1 2; do
  zsh -fc 'source "$1"; _cache_completion fixture-completion; [[ -z $DOT_COMPLETION ]]' -- "$tmp/cache.zsh"
done
[[ ! -e $cache && -e $cache.failed && $(grep -c call "$HOME/calls") == 1 ]]

# Exercise both ways to leave cooldown without sleeping.
export CASE=valid
for reason in expired upgraded; do
  echo 'export DOT_COMPLETION=good' > "$cache"
  touch -t 200101010101 "$cache"
  touch "$cache.failed"
  if [[ $reason == expired ]]; then
    touch -t 200201010101 "$tmp/bin/fixture-completion"
    touch -t 200301010101 "$cache.failed"
  else
    touch -t 203701010101 "$tmp/bin/fixture-completion"
  fi
  rm -f "$HOME/calls"
  zsh -fc 'source "$1"; _cache_completion fixture-completion; [[ $DOT_COMPLETION == new ]]' -- "$tmp/cache.zsh"
  [[ ! -e $cache.failed && $(grep -c call "$HOME/calls") == 1 ]]
done
# Isolate this rule from user excludes, nested ignores and .git/info/exclude.
(
  git init --quiet --template= "$tmp/ignore-test"
  cp .gitignore "$tmp/ignore-test/"
  cd "$tmp/ignore-test"
  ignored() { git -c core.excludesFile=/dev/null check-ignore -q --no-index -- "$1"; }
  visible() { local rc=0; ignored "$1" || rc=$?; [[ $rc == 1 ]]; }
  for path in .env .env.mkenv-temp .env.local .env.production nested/.env.production; do
    ignored "$path"
  done
  for path in .env.template .env.example nested/.env.example nested/.env.template; do
    visible "$path"
  done
  grep -Fvx '**/.env.*' .gitignore > reduced
  mv reduced .gitignore
  visible .env.production
  visible .env.mkenv-temp
)

# A refused or corrupt bootstrap must never reach Fish, even with a preinstalled fisher.
(
  step() { :; }
  fish() { touch "$tmp/unexpected"; }
  curl() { return 22; }
  if fish_plugins; then exit 1; fi
  curl() {
    while [[ $# -gt 1 && $1 != -o ]]; do shift; done
    echo invalid > "$2"
  }
  if fish_plugins 2>"$tmp/error"; then exit 1; fi
  grep -q 'Fisher bootstrap checksum mismatch' "$tmp/error"
  [[ ! -e $tmp/unexpected ]]
  # Use a harmless synthetic function in place of remote code.
  curl() {
    [[ $1 == -q && $2 == -fsS && $7 == -o ]] || return 1
    printf '%s\n' "$8" > "$tmp/bootstrap-path"
    echo 'function fisher; echo "$argv" > "$HOME/fisher-args"; return "$FISHER_RC"; end' > "$8"
  }
  sha256sum() {
    cat >/dev/null
    echo '59640d07bda182f2ad0fdfe9dc8a799fb79f46e6e5fc460354ffe2e21f759688  -'
  }
  unset -f fish
  for FISHER_RC in 0 7; do
    export FISHER_RC
    rm -f "$HOME/fisher-args"
    rc=0
    fish_plugins || rc=$?
    [[ $rc == "$FISHER_RC" ]]
    grep -qx update "$HOME/fisher-args"
    [[ ! -e $(cat "$tmp/bootstrap-path") ]]
  done
)
echo 'Maintenance checks passed'
