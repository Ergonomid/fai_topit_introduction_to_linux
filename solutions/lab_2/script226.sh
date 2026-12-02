file=$1
mode=$2
lines=$3

[ -r "$file" ] || exit 0

case "$mode" in
    h) head -n "$lines" "$file" 2>/dev/null ;;
    t) tail -n "$lines" "$file" 2>/dev/null ;;
    *)
        echo "Ошибка: второй параметр должен быть h (начало) или t (конец)." >&2
        exit 1
        ;;
esac
