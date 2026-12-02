operations=100000
NUMBER="1.23456" 

calculate_multiplications() {
    local i
    {
        echo "scale=10"
        for ((i = 0; i < operations; i++)); do
            printf '%s * %s\n' "$NUMBER" "$NUMBER"
        done
    } | bc >/dev/null
}

start_ns=$(date +%s%N)
calculate_multiplications
end_ns=$(date +%s%N)

elapsed_ns=$((end_ns - start_ns))

flops=$(printf 'scale=2; %s * 1000000000 / %s\n' "$operations" "$elapsed_ns" | bc)
elapsed_s=$(printf 'scale=6; %s / 1000000000\n' "$elapsed_ns" | bc)

echo "Выполнено умножений: $operations"
echo "Множитель: $NUMBER"
echo "Затраченное время: ${elapsed_s} с"
echo "Упрощённая оценка: ${flops} FLOPS"
