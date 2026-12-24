#!/bin/bash
set -eu
b=$1
[[ $EUID = 0 && $b =~ ^/root/board-zabbix\.[a-zA-Z0-9]+$ && -f $b/original ]] || exit 1
systemctl stop zabbix-agent2
cp -a "$b/original" /etc/zabbix_agent2.conf
restore() {
 if [[ -f $b/$1 ]]; then cp -a "$b/$1" "$2"; else rm -f "$2"; fi
}
restore drop /etc/systemd/system/zabbix-agent2.service.d/90-board-kit.conf
restore frame /etc/systemd/system/board-rtsp.service.d/90-board-frame.conf
if [[ -f $b/acl && -d /run/board-stream ]]; then setfacl --set-file="$b/acl" /run/board-stream; fi
systemctl daemon-reload
if [[ -f $b/enabled ]]; then systemctl enable zabbix-agent2; else systemctl disable zabbix-agent2; fi
if [[ -f $b/active ]]; then systemctl start zabbix-agent2; fi
echo 'Previous agent configuration restored.'
