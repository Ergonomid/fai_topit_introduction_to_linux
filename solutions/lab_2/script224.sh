count=0

echo "Введите целые числа. Ввод завершится после первого чётного числа."

while true; do
    read number
    ((count++))
    if (( number % 2 ==0)); then
        break
    fi
done

echo "Количество считанных чисел: $count"

