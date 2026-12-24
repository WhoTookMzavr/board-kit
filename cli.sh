#!/bin/bash
set -euo pipefail
cd /usr/local/lib/board-kit
case ${1:-status} in
 monitor) exec 8>/run/board-kit.lock; flock -n 8; source ./wizard.sh; bash zabbix.sh; bash check.sh;;
 version) cat VERSION;;
 status) cat VERSION; systemctl --no-pager status board-rtsp zabbix-agent2 board-kit-update.timer;;
 logs) journalctl -u board-rtsp -u board-kit-update -u zabbix-agent2 -n 60 --no-pager;;
 test) bash check.sh;;
 update) bash bootstrap.sh update;;
 rollback) exec 8>/run/board-kit.lock; flock -n 8; bash manage.sh rollback;;
 pause) systemctl disable --now board-kit-update.timer;;
 resume) systemctl enable --now board-kit-update.timer;;
 *) echo 'board-kit status|monitor|version|logs|test|update|rollback|pause|resume'; exit 2;;
esac
