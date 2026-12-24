#!/bin/bash
set -eu
cd /
systemctl is-active zabbix-agent2 board-rtsp || true
systemctl is-enabled zabbix-agent2 board-rtsp || true
runuser -u zabbix -- /usr/sbin/zabbix_agent2 -T
for k in agent.hostname agent.ping system.uptime board.ip board.mac 'systemd.unit.info[board-rtsp.service,ActiveState]' 'proc.num[ffmpeg]' 'proc.num[mediamtx]' 'proc.num[parec]' 'net.tcp.listen[8554]' board.nvr.connections board.version board.frame.mtime; do
 runuser -u zabbix -- /usr/sbin/zabbix_agent2 -t "$k" || true
done
sleep 5
runuser -u zabbix -- /usr/sbin/zabbix_agent2 -t board.frame.mtime
journalctl -u zabbix-agent2 -n 100 --no-pager | grep -Ei 'hostname|active checks|fail|error' | tail -10 || true
