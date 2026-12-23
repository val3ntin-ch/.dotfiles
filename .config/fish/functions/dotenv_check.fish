function dotenv_check -d "List variable names defined in .env (no values)"
    if not test -f .env
        echo "no .env in cwd"
        return 1
    end
    sed -nE 's/^[[:blank:]]*(export[[:blank:]]+)?([A-Za-z_][A-Za-z_0-9]*)=.*/\2/p' .env | sort -u
end
