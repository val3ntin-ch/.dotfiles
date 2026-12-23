set -e
[[ -n $1 && "$HOME" == "$1/fixture" && -x "$1/bin/ya" ]] || exit 2
source .config/zsh/conf.d/functions.zsh
alias cat=false
source .config/zsh/conf.d/dotenv.zsh
unalias cat
if hdev -a 'codex; true'; then exit 1; else [[ $? == 2 ]]; fi
if yaziupdate; then exit 1; fi
export BEFORE=original
PLAIN=old
print -r -- "$HOME/a" > "$XDG_CACHE_HOME/zsh/dotenv-allowed.list"
cat > "$HOME/a/.env" <<'ENV'
# literal only
export BEFORE="first value"
PLAIN=new
NEWVAR=$(touch marker)
EMPTY=
ENV
cd "$HOME/a"
[[ $BEFORE == original ]]
dotenv allow
[[ $BEFORE == 'first value' && $NEWVAR == '$(touch marker)' && ! -e marker ]]
[[ ${+EMPTY} == 1 && -z $EMPTY && $PLAIN == new ]]
print 'BEFORE=second' > "$HOME/b/.env"
cd ../b
[[ $BEFORE == original && ${+NEWVAR} == 0 && $PLAIN == old && ${parameters[PLAIN]} == scalar ]]
dotenv
[[ $BEFORE == second ]]
cp ../a/.env .env
cd .
[[ $BEFORE == original ]]
cd ../a
[[ $BEFORE == 'first value' ]]
dotenv deny
[[ $BEFORE == original ]]
cd .
[[ $BEFORE == original ]]
dotenv allow
print 'BEFORE=changed' > .env
cd .
[[ $BEFORE == original ]]
print 'not-a-key secret' >> .env
[[ $(dotenv-check) == BEFORE ]]
if dotenv allow; then exit 1; fi
[[ $BEFORE == original ]]
print 'PATH=bad' > .env
if dotenv; then exit 1; fi
print 'BEFORE=final' > .env
dotenv allow
rm .env
ln -s ../b/.env .env
cd .
[[ $BEFORE == original ]]
if dotenv allow; then exit 1; fi
cd ..
[[ $BEFORE == original ]]
if grep -R -q 'first value' "$XDG_CACHE_HOME/zsh/dotenv"; then exit 1; fi
echo 'Dotenv checks passed'
