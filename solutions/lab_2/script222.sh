max=$1

for value in "$2" "$3"; do
    if (( value > max )); then
        max=$value
    fi
done
echo "Максимальное число: $max"

