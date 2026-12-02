for program in nano vi links; do
    if ! which "$program" >/dev/null 2>&1; then
        echo "Программа '$program' не установлена. Скрипт завершён." >&2
        exit 1
    fi
done

while true; do
    cat <<'MENU'

1 — открыть редактор nano
2 — открыть редактор vi
3 — открыть браузер links
4 — выйти
MENU
    read -r -p "Выберите пункт меню [1-4]: " choice

    case "$choice" in
        1) nano ;;
        2) vi ;;
        3) links ;;
        4)
            echo "Выход из меню."
            exit 0
           ;;
    esac
done
