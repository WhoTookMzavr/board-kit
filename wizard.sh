#!/bin/bash
set -euo pipefail
echo "Board Kit $(cat VERSION) • Настройка панели"
host=$(hostname)
read -rp "Полное имя узла по правилам здания [$host], имя ОС не изменится: " value
host=${value:-$host}
[[ $host =~ ^[a-zA-Z0-9._-]{1,128}$ ]] || { echo "Проверьте имя узла"; exit 1; }
read -rp "Адрес Zabbix (DNS или IPv4, без порта): " server
[[ $server =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}$ ]] || { echo "Проверьте введённое значение"; exit 1; }
while true; do
 read -rp "Метка авторегистрации Zabbix (получите у администратора): " metadata
 [[ $metadata =~ ^[a-zA-Z0-9._-]{1,100}$ ]] && break
 echo "Обязательное поле. Используйте латиницу, цифры, точку, дефис или подчёркивание."
done
read -rp "IPv4 регистратора этого здания: " nvr
python3 -c 'import ipaddress,sys;ipaddress.IPv4Address(sys.argv[1])' "$nvr"
iface=$(ip -4 route get "$nvr" | awk 'NR==1 {for(i=1;i<NF;i++) if($i=="dev") print $(i+1)}')
read -rp "Сетевой интерфейс [$iface]: " value
export BOARD_IFACE=${value:-$iface}
export host server metadata nvr
echo "Узел $host, регистратор $nvr, Zabbix $server:10051 (без TLS)."
