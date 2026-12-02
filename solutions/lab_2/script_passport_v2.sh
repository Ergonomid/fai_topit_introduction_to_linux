
mkdir -p PASSPORT/log PASSPORT/tmp

date > PASSPORT/tmp/host.tmp
hostname >> PASSPORT/tmp/host.tmp

whoami > PASSPORT/tmp/user.tmp
who >> PASSPORT/tmp/user.tmp

pwd  > PASSPORT/tmp/dir.tmp
ls >> PASSPORT/tmp/dir.tmp

{
    uname -s
    uname -r
    uname -m
    uname -o 2>/dev/null || echo "unknown"
} > PASSPORT/tmp/kernel.tmp
# Версия ОС
cat /etc/os-release > PASSPORT/tmp/os.tmp

# Модель и частота процессора
lscpu > PASSPORT/tmp/cpu_raw.tmp

# Объём физической памяти
free -h > PASSPORT/tmp/mem.tmp
# Материнская плата и BIOS
dmidecode -t baseboard > PASSPORT/tmp/board.tmp 2>&1
dmidecode -t bios > PASSPORT/tmp/bios.tmp 2>&1

# --- Устройства на шине PCI ---
lspci > PASSPORT/tmp/pci.tmp

cpu_model=$(grep -i "^Model name" PASSPORT/tmp/cpu_raw.tmp | sed -E 's/^Model name:\s*//')
[ -z "$cpu_model" ] && cpu_model="unknown"

cpu_mhz=$(grep -i "^CPU MHz" PASSPORT/tmp/cpu_raw.tmp | sed -E 's/^CPU MHz:\s*//')
cpu_max_mhz=$(grep -i "^CPU max MHz" PASSPORT/tmp/cpu_raw.tmp | sed -E 's/^CPU max MHz:\s*//')
[ -z "$cpu_mhz" ] && cpu_mhz="unknown"
[ -z "$cpu_max_mhz" ] && cpu_max_mhz="unknown"

cpu_count=$(grep -i "^CPU(s):" PASSPORT/tmp/cpu_raw.tmp | sed -E 's/^CPU\(s\):\s*//')
[ -z "$cpu_count" ] && cpu_count="unknown"

cache_info=$(grep -iE "^L1d cache|^L1i cache|^L2 cache|^L3 cache" PASSPORT/tmp/cpu_raw.tmp)
[ -z "$cache_info" ] && cache_info="Информация о кэше недоступна"

mem_total=$(grep -i "^Mem:" PASSPORT/tmp/mem.tmp | awk '{print $2}')
[ -z "$mem_total" ] && mem_total="unknown"

board_vendor=$(grep -i "Manufacturer" PASSPORT/tmp/board.tmp | head -n1 | sed -E 's/^\s*Manufacturer:\s*//')
board_product=$(grep -i "Product Name" PASSPORT/tmp/board.tmp | head -n1 | sed -E 's/^\s*Product Name:\s*//')
[ -z "$board_vendor" ] && board_vendor="N/A (нужны права root)"
[ -z "$board_product" ] && board_product="N/A (нужны права root)"

bios_vendor=$(grep -i "Vendor" PASSPORT/tmp/bios.tmp | head -n1 | sed -E 's/^\s*Vendor:\s*//')
bios_version=$(grep -i "Version" PASSPORT/tmp/bios.tmp | head -n1 | sed -E 's/^\s*Version:\s*//')
bios_date=$(grep -i "Release Date" PASSPORT/tmp/bios.tmp | head -n1 | sed -E 's/^\s*Release Date:\s*//')
[ -z "$bios_vendor" ] && bios_vendor="N/A (нужны права root)"
[ -z "$bios_version" ] && bios_version="N/A (нужны права root)"
[ -z "$bios_date" ] && bios_date="N/A (нужны права root)"

echo "=== Информация о хосте  ===" > PASSPORT/passport.txt
cat PASSPORT/tmp/host.tmp >> PASSPORT/passport.txt

echo "" >> PASSPORT/passport.txt
echo "=== Информация о пользователе ===" >> PASSPORT/passport.txt
cat PASSPORT/tmp/user.tmp >> PASSPORT/passport.txt

echo "" >> PASSPORT/passport.txt
echo "=== Выбранный каталог и список файлов ===" >> PASSPORT/passport.txt
cat PASSPORT/tmp/dir.tmp >> PASSPORT/passport.txt

echo "=== Ядро и разрядность системы ===" > PASSPORT/inventory.txt
{
    echo "ОС (kernel name):   $(sed -n '1p' PASSPORT/tmp/kernel.tmp)"
    echo "Версия ядра:        $(sed -n '2p' PASSPORT/tmp/kernel.tmp)"
    echo "Архитектура:        $(sed -n '3p' PASSPORT/tmp/kernel.tmp)"
    echo "Операционная система (uname -o): $(sed -n '4p' PASSPORT/tmp/kernel.tmp)"
} >> PASSPORT/inventory.txt

echo "" >> PASSPORT/inventory.txt
echo "=== Версия операционной системы (/etc/os-release) ===" >> PASSPORT/inventory.txt
cat PASSPORT/tmp/os.tmp >> PASSPORT/inventory.txt

echo "" >> PASSPORT/inventory.txt
echo "=== Процессор ===" >> PASSPORT/inventory.txt
{
    echo "Модель:                 $cpu_model"
    echo "Текущая частота (MHz):  $cpu_mhz"
    echo "Максимальная частота:   $cpu_max_mhz"
    echo "Количество логических ядер: $cpu_count"
    echo ""
    echo "Кэш процессора:"
    echo "$cache_info"
} >> PASSPORT/inventory.txt

echo "" >> PASSPORT/inventory.txt
echo "=== Память ===" >> PASSPORT/inventory.txt
echo "Объём физической памяти: $mem_total" >> PASSPORT/inventory.txt

echo "" >> PASSPORT/inventory.txt
echo "=== Материнская плата ===" >> PASSPORT/inventory.txt
{
    echo "Производитель: $board_vendor"
    echo "Модель:        $board_product"
} >> PASSPORT/inventory.txt

echo "" >> PASSPORT/inventory.txt
echo "=== BIOS ===" >> PASSPORT/inventory.txt
{
    echo "Производитель:  $bios_vendor"
    echo "Версия:         $bios_version"
    echo "Дата выпуска:   $bios_date"
} >> PASSPORT/inventory.txt

echo "" >> PASSPORT/inventory.txt
echo "=== Устройства на шине PCI ===" >> PASSPORT/inventory.txt
cat PASSPORT/tmp/pci.tmp >> PASSPORT/inventory.txt

echo "Скрипт был запущен: $(date)" >> PASSPORT/log/report.log
echo "Пользователь: $(whoami), UID: $(id -u)" >> PASSPORT/log/report.log

find PASSPORT -name "*.tmp" -type f -delete

echo "Отчёт диагностики сохранён в PASSPORT/passport.txt"
echo "Инвентаризационный отчёт сохранён в PASSPORT/inventory.txt"
