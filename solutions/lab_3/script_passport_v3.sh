SCRIPT_NAME="$(basename "$0")"
REPORT_VERSION="v3"
BASE_DIR="PASSPORT"
LOG_DIR="${BASE_DIR}/log"
TMP_DIR="${BASE_DIR}/tmp"
PASSPORT_FILE="${BASE_DIR}/passport.txt"
INVENTORY_FILE="${BASE_DIR}/inventory.txt"
LOG_FILE="${LOG_DIR}/report.log"
SUDO_CMD=""
PRIV_MODE=""

die() {
    local code="${2:-1}"
    echo "Ошибка: $1" >&2
    exit "$code"
}

cleanup() {
    if [ -n "${TMP_DIR:-}" ] && [ -d "$TMP_DIR" ]; then
        find "$TMP_DIR" -maxdepth 1 -name "*.tmp" -type f -delete 2>/dev/null || true
    fi
}

trap cleanup EXIT INT TERM

usage() {
    cat <<EOF
Использование: ${SCRIPT_NAME} [ОПЦИИ] [ФАЙЛ_ОТЧЁТА]

Собирает диагностический и инвентаризационный отчёт системы (формат ${REPORT_VERSION}),
включая аудит безопасности (пользователи, sshd, топ-5 процессов, подозрительные
учётные записи, SUID-файлы).

Опции:
  -o, --output ФАЙЛ   Путь к итоговому файлу отчёта (по умолчанию: PASSPORT/inventory.txt)
  -h, --help          Показать эту справку и выйти

Примеры:
  sudo ./${SCRIPT_NAME}
  ./${SCRIPT_NAME} -o /tmp/audit.txt
  ./${SCRIPT_NAME} PASSPORT/custom_inventory.txt
EOF
}

check_privileges() {
    if [ "$EUID" -eq 0 ]; then
        SUDO_CMD=""
        PRIV_MODE="root (UID=0)"
        return 0
    fi

    if ! command -v sudo >/dev/null 2>&1; then
        die "скрипт требует прав root или установленной утилиты sudo (текущий пользователь: $(whoami), UID=${EUID})." 1
    fi

    if id -nG 2>/dev/null | grep -qw "sudo" || sudo -n true >/dev/null 2>&1; then
        if sudo -n true >/dev/null 2>&1 || sudo -v; then
            SUDO_CMD="sudo"
            PRIV_MODE="пользователь $(whoami) (UID=${EUID}) с повышением через sudo"
            return 0
        else
            die "не удалось подтвердить права sudo для пользователя $(whoami)." 1
        fi
    fi

    die "недостаточно прав: пользователь $(whoami) (UID=${EUID}) не является root и не имеет доступа к sudo." 1
}

check_tool() {
    local cmd="$1"
    local pkg="$2"
    local required="${3:-optional}"

    if command -v "$cmd" >/dev/null 2>&1 || [ -x "/usr/sbin/$cmd" ] || [ -x "/sbin/$cmd" ]; then
        return 0
    fi

    if [ "$required" = "required" ]; then
        die "обязательная утилита '${cmd}' не найдена. Установите пакет: sudo apt install ${pkg}" 2
    else
        echo "Предупреждение: утилита '${cmd}' не найдена (рекомендуемый пакет: ${pkg})." >&2
        return 1
    fi
}

write_section() {
    local title="$1"
    local target="$2"
    local source_file="${3:-}"

    {
        echo ""
        echo "=== ${title} ==="
        if [ -n "$source_file" ] && [ -f "$source_file" ]; then
            cat "$source_file"
        else
            cat
        fi
    } >> "$target"
}

log_run() {
    local report_path="$1"
    {
        echo "$(date '+%Y-%m-%d %H:%M:%S %Z') | format=${REPORT_VERSION} | user=$(whoami) | uid=$(id -u) | mode=${PRIV_MODE} | report=${report_path}"
    } >> "$LOG_FILE"
}

run_priv() {
    if [ -n "$SUDO_CMD" ]; then
        "$SUDO_CMD" "$@"
    else
        "$@"
    fi
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        -o|--output)
            [ "$#" -ge 2 ] || die "для опции $1 требуется указать путь к файлу." 1
            INVENTORY_FILE="$2"
            shift 2
            ;;
        -*)
            die "неизвестная опция: $1. Используйте -h для справки." 1
            ;;
        *)
            INVENTORY_FILE="$1"
            shift
            ;;
    esac
done

check_privileges

check_tool lscpu util-linux required
check_tool lspci pciutils optional
check_tool dmidecode dmidecode optional
check_tool sshd openssh-server optional
check_tool lastlog2 lastlog2 optional

mkdir -p "$LOG_DIR" "$TMP_DIR" "$(dirname "$INVENTORY_FILE")"

date > "${TMP_DIR}/host.tmp"
hostname >> "${TMP_DIR}/host.tmp"

whoami > "${TMP_DIR}/user.tmp"
who >> "${TMP_DIR}/user.tmp"

pwd > "${TMP_DIR}/dir.tmp"
ls >> "${TMP_DIR}/dir.tmp"

{
    uname -s
    uname -r
    uname -m
    uname -o 2>/dev/null || echo "unknown"
} > "${TMP_DIR}/kernel.tmp"

cat /etc/os-release > "${TMP_DIR}/os.tmp"
LC_ALL=C lscpu > "${TMP_DIR}/cpu_raw.tmp"
free -h > "${TMP_DIR}/mem.tmp"

if command -v dmidecode >/dev/null 2>&1 || [ -x /usr/sbin/dmidecode ]; then
    run_priv dmidecode -t baseboard > "${TMP_DIR}/board.tmp" 2>&1 || true
    run_priv dmidecode -t bios > "${TMP_DIR}/bios.tmp" 2>&1 || true
else
    echo "dmidecode не установлен" > "${TMP_DIR}/board.tmp"
    echo "dmidecode не установлен" > "${TMP_DIR}/bios.tmp"
fi

if command -v lspci >/dev/null 2>&1; then
    lspci > "${TMP_DIR}/pci.tmp"
else
    echo "lspci не установлен (пакет pciutils)" > "${TMP_DIR}/pci.tmp"
fi

{
    printf '%-12s %-6s %-24s %-28s %s\n' "USER" "UID" "GROUPS" "LAST_LOGIN" "PASSWORD_CHANGED"
    printf '%-12s %-6s %-24s %-28s %s\n' "----" "---" "------" "----------" "----------------"
    while IFS=: read -r uname _ uid _; do
        if [ "$uid" -eq 0 ] || { [ "$uid" -ge 1000 ] && [ "$uid" -lt 65534 ]; }; then
            groups_list="$(id -nG "$uname" 2>/dev/null | tr ' ' ',')"
            [ -z "$groups_list" ] && groups_list="нет данных"

            last_login=""
            if command -v lastlog2 >/dev/null 2>&1; then
                ll_line="$(LC_ALL=C lastlog2 -u "$uname" 2>/dev/null | tail -n +2 | head -n 1)"
                if [ -n "$ll_line" ]; then
                    if echo "$ll_line" | grep -q "Never logged in"; then
                        last_login="Never logged in"
                    else
                        last_login="$(echo "$ll_line" | sed -E 's/.*((Mon|Tue|Wed|Thu|Fri|Sat|Sun)[[:space:]]+.*)/\1/' | tr -s ' ')"
                    fi
                fi
            fi
            if [ -z "$last_login" ] && command -v lslogins >/dev/null 2>&1; then
                ll_alt="$(LC_ALL=C lslogins -u --noheadings -o LAST-LOGIN "$uname" 2>/dev/null | xargs)"
                [ -n "$ll_alt" ] && last_login="$ll_alt"
            fi
            [ -z "$last_login" ] && last_login="нет данных"

            pw_changed="$(LC_ALL=C run_priv chage -l "$uname" 2>/dev/null | grep -i '^Last password change' | sed -E 's/^[^:]+:[[:space:]]*//')"
            [ -z "$pw_changed" ] && pw_changed="нет данных"

            printf '%-12s %-6s %-24s %-28s %s\n' "$uname" "$uid" "$groups_list" "$last_login" "$pw_changed"
        fi
    done < <(getent passwd)
} > "${TMP_DIR}/sec_users.tmp"

{
    SSHD_BIN="$(command -v sshd 2>/dev/null || echo /usr/sbin/sshd)"
    if [ -x "$SSHD_BIN" ]; then
        run_priv "$SSHD_BIN" -T > "${TMP_DIR}/sshd_t.tmp" 2>&1 || true
        printf '%-26s %-24s %s\n' "PARAMETER" "EFFECTIVE_VALUE" "SOURCE"
        printf '%-26s %-24s %s\n' "---------" "---------------" "------"
        for param in permitrootlogin port logingracetime maxauthtries passwordauthentication pubkeyauthentication; do
            eff_val="$(grep -i "^${param} " "${TMP_DIR}/sshd_t.tmp" | head -n 1 | awk '{$1=""; sub(/^ /, ""); print}')"
            [ -z "$eff_val" ] && eff_val="нет данных"

            cfg_src=""
            for cfg_file in /etc/ssh/sshd_config.d/*.conf /etc/ssh/sshd_config; do
                [ -r "$cfg_file" ] || continue
                if grep -qiE "^[[:space:]]*${param}[[:space:]]+" "$cfg_file"; then
                    cfg_src="явно в ${cfg_file}"
                    break
                fi
            done
            [ -z "$cfg_src" ] && cfg_src="по умолчанию"

            printf '%-26s %-24s %s\n' "$param" "$eff_val" "$cfg_src"
        done
    else
        echo "Сервер sshd не установлен (пакет openssh-server)."
    fi
} > "${TMP_DIR}/sec_sshd.tmp"

ps -eo pid,ppid,user,%mem,cmd --sort=-%mem | head -n 6 > "${TMP_DIR}/sec_top5.tmp"

{
    empty_pw="$(run_priv awk -F: '$2 == "" {print $1}' /etc/shadow 2>/dev/null)"
    extra_uid0="$(getent passwd | awk -F: '$3 == 0 && $1 != "root" {print $1}')"

    echo "Пользователи с пустым паролем (/etc/shadow):"
    if [ -n "$empty_pw" ]; then
        echo "$empty_pw"
    else
        echo "  Не обнаружено"
    fi

    echo "Пользователи с UID 0, кроме root:"
    if [ -n "$extra_uid0" ]; then
        echo "$extra_uid0"
    else
        echo "  Не обнаружено"
    fi
} > "${TMP_DIR}/sec_suspicious.tmp"

{
    suid_list="$(find /usr/bin /usr/sbin -type f -perm -4000 2>/dev/null | sort)"
    if [ -n "$suid_list" ]; then
        # Вывод прав, владельца и пути
        while IFS= read -r fpath; do
            ls -l "$fpath"
        done <<< "$suid_list"
    else
        echo "Файлы с битом SUID в /usr/bin и /usr/sbin не обнаружены."
    fi
} > "${TMP_DIR}/sec_suid.tmp"

cpu_model="$(grep -i "^Model name" "${TMP_DIR}/cpu_raw.tmp" | sed -E 's/^Model name:\s*//')"
[ -z "$cpu_model" ] && cpu_model="unknown"

cpu_mhz="$(grep -i "^CPU MHz" "${TMP_DIR}/cpu_raw.tmp" | sed -E 's/^CPU MHz:\s*//')"
cpu_max_mhz="$(grep -i "^CPU max MHz" "${TMP_DIR}/cpu_raw.tmp" | sed -E 's/^CPU max MHz:\s*//')"
[ -z "$cpu_mhz" ] && cpu_mhz="unknown"
[ -z "$cpu_max_mhz" ] && cpu_max_mhz="unknown"

cpu_count="$(grep -i "^CPU(s):" "${TMP_DIR}/cpu_raw.tmp" | sed -E 's/^CPU\(s\):\s*//')"
[ -z "$cpu_count" ] && cpu_count="unknown"

cache_info="$(grep -iE "^L1d cache|^L1i cache|^L2 cache|^L3 cache" "${TMP_DIR}/cpu_raw.tmp")"
[ -z "$cache_info" ] && cache_info="Информация о кэше недоступна"

mem_total="$(grep -i "^Mem:" "${TMP_DIR}/mem.tmp" | awk '{print $2}')"
[ -z "$mem_total" ] && mem_total="unknown"

board_vendor="$(grep -i "Manufacturer" "${TMP_DIR}/board.tmp" | head -n1 | sed -E 's/^\s*Manufacturer:\s*//')"
board_product="$(grep -i "Product Name" "${TMP_DIR}/board.tmp" | head -n1 | sed -E 's/^\s*Product Name:\s*//')"
[ -z "$board_vendor" ] && board_vendor="N/A (нужны права root)"
[ -z "$board_product" ] && board_product="N/A (нужны права root)"

bios_vendor="$(grep -i "Vendor" "${TMP_DIR}/bios.tmp" | head -n1 | sed -E 's/^\s*Vendor:\s*//')"
bios_version="$(grep -i "Version" "${TMP_DIR}/bios.tmp" | head -n1 | sed -E 's/^\s*Version:\s*//')"
bios_date="$(grep -i "Release Date" "${TMP_DIR}/bios.tmp" | head -n1 | sed -E 's/^\s*Release Date:\s*//')"
[ -z "$bios_vendor" ] && bios_vendor="N/A (нужны права root)"
[ -z "$bios_version" ] && bios_version="N/A (нужны права root)"
[ -z "$bios_date" ] && bios_date="N/A (нужны права root)"

: > "$PASSPORT_FILE"
write_section "Информация о хосте" "$PASSPORT_FILE" "${TMP_DIR}/host.tmp"
write_section "Информация о пользователе" "$PASSPORT_FILE" "${TMP_DIR}/user.tmp"
write_section "Выбранный каталог и список файлов" "$PASSPORT_FILE" "${TMP_DIR}/dir.tmp"

{
    echo "Инвентаризационный отчёт и аудит безопасности (формат ${REPORT_VERSION})"
    echo "Дата формирования: $(date '+%Y-%m-%d %H:%M:%S %Z')"
    echo "Режим запуска: ${PRIV_MODE}"
    echo "Примечание: чтение /etc/shadow, chage -l, dmidecode и sshd -T выполняется с правами root."
} > "$INVENTORY_FILE"

write_section "Ядро и разрядность системы" "$INVENTORY_FILE" <<EOF
ОС (kernel name):   $(sed -n '1p' "${TMP_DIR}/kernel.tmp")
Версия ядра:        $(sed -n '2p' "${TMP_DIR}/kernel.tmp")
Архитектура:        $(sed -n '3p' "${TMP_DIR}/kernel.tmp")
Операционная система (uname -o): $(sed -n '4p' "${TMP_DIR}/kernel.tmp")
EOF

write_section "Версия операционной системы (/etc/os-release)" "$INVENTORY_FILE" "${TMP_DIR}/os.tmp"

write_section "Процессор" "$INVENTORY_FILE" <<EOF
Модель:                 ${cpu_model}
Текущая частота (MHz):  ${cpu_mhz}
Максимальная частота:   ${cpu_max_mhz}
Количество логических ядер: ${cpu_count}

Кэш процессора:
${cache_info}
EOF

write_section "Память" "$INVENTORY_FILE" <<EOF
Объём физической памяти: ${mem_total}
EOF

write_section "Материнская плата" "$INVENTORY_FILE" <<EOF
Производитель: ${board_vendor}
Модель:        ${board_product}
EOF

write_section "BIOS" "$INVENTORY_FILE" <<EOF
Производитель:  ${bios_vendor}
Версия:         ${bios_version}
Дата выпуска:   ${bios_date}
EOF

write_section "Устройства на шине PCI" "$INVENTORY_FILE" "${TMP_DIR}/pci.tmp"

write_section "Пользователи" "$INVENTORY_FILE" "${TMP_DIR}/sec_users.tmp"
write_section "Параметры sshd" "$INVENTORY_FILE" "${TMP_DIR}/sec_sshd.tmp"
write_section "Топ-5 процессов (по памяти)" "$INVENTORY_FILE" "${TMP_DIR}/sec_top5.tmp"
write_section "Подозрительные учётные записи" "$INVENTORY_FILE" "${TMP_DIR}/sec_suspicious.tmp"
write_section "Файлы с suid (/usr/bin, /usr/sbin)" "$INVENTORY_FILE" "${TMP_DIR}/sec_suid.tmp"

log_run "$INVENTORY_FILE"

echo "Отчёт диагностики сохранён в ${PASSPORT_FILE}"
echo "Инвентаризационный отчёт сохранён в ${INVENTORY_FILE}"
