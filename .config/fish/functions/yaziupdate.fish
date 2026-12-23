function yaziupdate -d "Pull latest yazi plugin revs, then remind to commit package.toml"
    pushd ~/.config/yazi; or return 1
    ya pkg upgrade
    set -l result $status
    popd; or return 1
    test $result -eq 0; or return $result
    if not git -C ~/.dotfiles diff --quiet -- .config/yazi/package.toml
        echo "package.toml changed — commit it to sync this update to other machines:"
        echo "  cd ~/.dotfiles && git add .config/yazi/package.toml && git commit -m 'chore(yazi): update plugins'"
    else
        echo "package.toml unchanged — already on latest"
    end
end
