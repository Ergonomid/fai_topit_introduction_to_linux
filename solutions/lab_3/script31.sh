if [ "$EUID" -ne 0 ]; then
    echo "Ошибка: скрипт должен запускаться от имени root (или через sudo)." >&2
    exit 1
fi

if [ "$#" -ne 2 ]; then
    echo "Использование: $0 <количество> <начальный_номер>" >&2
    exit 1
fi

if ! [[ "$1" =~ ^[0-9]+$ && "$2" =~ ^[0-9]+$ ]] || [ "$1" -lt 1 ] || [ "$2" -lt 1 ]; then
    echo "Ошибка: параметры должны быть положительными целыми числами." >&2
    exit 2
fi

count=$1
start=$2

for ((i = start; i < start + count; i++)); do
    name="u$i"

    if id "$name" >/dev/null 2>&1; then
        echo "Пользователь $name уже существует — пропуск."
        continue
    fi

    useradd -m -s /bin/bash "$name"
    printf '%s:%s\n' "$name" "DerParol$i" | chpasswd
    echo "Создан пользователь $name."
done
