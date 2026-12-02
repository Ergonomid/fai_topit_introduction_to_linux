strings=()
echo "Введите строки. Для завершения ввода введите q"
while IFS= read -r line;do
    if [ "$line" = "q" ]; then
        break
    fi
    strings+=("$line")
done

echo "Считанные строки: ${strings[*]}"
