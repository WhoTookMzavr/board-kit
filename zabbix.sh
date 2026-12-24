#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
trap 'echo "Ошибка Zabbix, строка $LINENO, код $?" >&2' ERR
[[ $EUID == 0 ]] || exit 1
if [[ -f SHA256SUMS ]]; then sha256sum --quiet -c SHA256SUMS; fi
 : "${host:?}" "${server:?}" "${metadata:?}" "${nvr:?}"
iface=$BOARD_IFACE
[[ $iface =~ ^[a-zA-Z0-9_.-]+$ && -r /sys/class/net/$iface/address ]] || { echo "Check BOARD_IFACE"; exit 1; }
rpm -q zabbix7.0-agent2.x86_64 >/dev/null 2>&1 || dnf -y install zabbix7.0-agent2.x86_64
command -v setfacl >/dev/null || dnf -y install acl
acl=$(command -v setfacl)
cfg=/etc/zabbix_agent2.conf
bin=/usr/sbin/zabbix_agent2
unit=/etc/systemd/system
drop=$unit/zabbix-agent2.service.d/90-board-kit.conf
frame=$unit/board-rtsp.service.d/90-board-frame.conf
[[ -f $cfg && ! -L $cfg && -x $bin ]] || { echo "Проверьте пути $cfg и $bin"; exit 1; }
if grep -Eq '^[[:space:]]*TLS' "$cfg"; then echo "TLS configuration found. Preserve and merge manually."; exit 1; fi
if ! grep -qx '# board-kit v6' "$cfg"; then
 echo "Заменить $cfg с резервным копированием? Сервер $server, без TLS."
 while true; do
  read -rp "Заменить конфиг Zabbix? Введите да или нет: " ok || { echo "Ввод прерван"; exit 1; }
  case "${ok,,}" in
   yes|y|да|д) break;;
   no|n|нет|н) echo "Настройка агента пропущена"; exit 1;;
   *) echo "Введите да (YES) или нет (NO).";;
  esac
 done
fi
b=$(mktemp -d /root/board-zabbix.XXXXXXXX)
echo "Zabbix backup: $b"
cp -a "$cfg" "$b/original"
if [[ -f $drop ]]; then cp -a "$drop" "$b/drop"; fi
if [[ -f $frame ]]; then cp -a "$frame" "$b/frame"; fi
systemctl is-active --quiet zabbix-agent2 && touch "$b/active"
systemctl is-enabled --quiet zabbix-agent2 && touch "$b/enabled"
install -d -m 755 "$(dirname "$drop")" "$(dirname "$frame")"
tmp=$(mktemp /etc/.agent2.XXXXXX)
trap 'rm -f "$tmp"' EXIT
cat >"$tmp" <<EOF
# board-kit v6
PidFile=/run/zabbix-agent2/zabbix_agent2.pid
LogType=console
ServerActive=$server:10051
Hostname=$host
HostMetadata=$metadata
RefreshActiveChecks=60
ForceActiveChecksOnStart=1
BufferSend=5
BufferSize=1000
Timeout=5
ControlSocket=/run/zabbix-agent2/agent.sock
PluginSocket=/run/zabbix-agent2/plugin.sock
Include=/etc/zabbix_agent2.d/plugins.d/*.conf
UserParameter=board.ip,ip -4 -o addr show dev $iface scope global | awk '{print \$4}' | cut -d/ -f1 | head -1
UserParameter=board.nvr.connections,ss -Htn state established '( sport = :8554 and dst $nvr )' | wc -l
UserParameter=board.version,cat /usr/local/lib/board-kit/VERSION
UserParameter=board.mac,cat /sys/class/net/$iface/address
UserParameter=board.frame.mtime,stat -c %Y /run/board-stream/frame 2>/dev/null || echo 0
EOF
chown root:zabbix "$tmp"
chmod 640 "$tmp"
check() { (cd / && runuser -u zabbix -- "$bin" -c "$tmp" "$@"); }
check -T
for k in agent.hostname board.ip board.mac; do
 result=$(check -t "$k")
 echo "$result"
 [[ $result =~ \[[st]\|.+\] ]] || { echo "Нет значения $k"; exit 1; }
 if [[ $k == agent.hostname ]]; then [[ $result == *"|$host]"* ]] || { echo "Проверьте имя агента"; exit 1; }; fi
done
trap 'rc=$?; rm -f "$tmp"; if ((rc)); then bash rollback-agent.sh "$b" || echo "Check backup $b"; fi' EXIT
install -m 640 -o root -g zabbix "$tmp" "$cfg"
cat >"$drop" <<'EOF'
[Service]
Restart=always
RestartSec=10
RuntimeDirectory=zabbix-agent2
RuntimeDirectoryMode=0750
EOF
cat >"$frame" <<EOF
[Service]
ExecStartPost=-+$acl -m u:zabbix:--x /run/board-stream
EOF
if [[ -d /run/board-stream ]]; then
 getfacl -cp /run/board-stream >"$b/acl"
 "$acl" -m u:zabbix:--x /run/board-stream
fi
systemctl daemon-reload
systemctl enable zabbix-agent2
systemctl restart zabbix-agent2
sleep 4
systemctl is-active --quiet zabbix-agent2
trap - EXIT
rm -f "$tmp"
echo "Local agent started. Verify Latest data in Zabbix."

