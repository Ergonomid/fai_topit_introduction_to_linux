LOG_FILE="$HOME/script32.log"

while true; do
    printf '%s PID=%s PPID=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$$" "$PPID" >> "$LOG_FILE"
    sleep 2
done
