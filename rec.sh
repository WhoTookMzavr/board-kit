#!/bin/bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root"; exit 1; }
d=/var/lib/board-recordings
r=/run/board-record
unit=board-rtsp.service
case ${1:-install} in
install)
  test -x /opt/board-rtsp/mediamtx && test -f /opt/board-rtsp/server.yml || { echo "Install board-rtsp first"; exit 1; }
  if systemctl is-active --quiet board-record; then echo 'Stop recording before reinstalling'; exit 1; fi
  install -d -m 700 -o boardrtsp -g boardrtsp "$d"
  install -d /etc/systemd/system/board-rtsp.service.d /usr/local/sbin
  install -m 755 "$0" /usr/local/sbin/board-record
  cat >/etc/systemd/system/board-rtsp.service.d/record.conf <<'EOF'
[Service]
ReadWritePaths=/var/lib/board-recordings
EnvironmentFile=-/run/board-record/record.env
EOF
  cat >/etc/systemd/system/board-record.service <<'EOF'
[Unit]
Description=Local camera and microphone recording (manual)
[Service]
Type=simple
RuntimeDirectory=board-record
RuntimeDirectoryMode=0700
ExecStart=/usr/local/sbin/board-record run
ExecStopPost=/usr/local/sbin/board-record finish
TimeoutStopSec=120
EOF
  systemctl daemon-reload
  echo 'Ready. Start with systemctl start board-record. Stop with systemctl stop board-record.'
  ;;
run)
  [[ -d $r ]] || exit 1
  umask 077
  available() { df -Pk "$d" | awk 'END {print $4}'; }
  [[ $(available) -gt 5242880 ]] || { echo 'Need more than 5 GiB free'; exit 1; }
  if systemctl is-active --quiet "$unit"; then touch "$r/was-active"; fi
  cat >"$r/new" <<'EOF'
MTX_PATHS_CAMERA_RECORD=yes
MTX_PATHS_CAMERA_RECORDPATH=/var/lib/board-recordings/%path/%Y-%m-%d_%H-%M-%S-%f_%z
MTX_PATHS_CAMERA_RECORDFORMAT=fmp4
MTX_PATHS_CAMERA_RECORDSEGMENTDURATION=10m
MTX_PATHS_CAMERA_RECORDPARTDURATION=1s
MTX_PATHS_CAMERA_RECORDDELETEAFTER=0s
EOF
  touch "$r/begin"
  mv "$r/new" "$r/record.env"
  systemctl restart "$unit"
  echo "Waiting for video and audio from board-rtsp"
  missed=0
  while [[ $(available) -gt 5242880 ]]; do
    sleep 10
    if find "$d" -type f -name '*.mp4' -size +0c -newer "$r/begin" -mmin -1 -print -quit | grep -q .; then
      if [[ ! -e $r/ready ]]; then touch "$r/ready"; echo "Writing MP4 to $d/camera"; fi
      missed=0
    else
      missed=$((missed+1))
      if ((missed>=6)); then echo 'No recent MP4 data. Check board-rtsp journal and desktop audio session'; exit 1; fi
    fi
  done
  echo 'Stopped at 5 GiB reserve. Existing recordings retained.'
  ;;
finish)
  [[ -f $r/record.env ]] || exit 0
  rm -f "$r/record.env"
  if [[ -e $r/was-active ]]; then
    systemctl --no-block try-restart "$unit"
  else
    systemctl --no-block stop "$unit"
  fi
  ;;
*) echo 'Run bash board-record.sh to install'; exit 1;;
esac
