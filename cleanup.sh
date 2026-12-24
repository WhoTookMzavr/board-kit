#!/bin/bash
set -euo pipefail
[[ $EUID = 0 ]] || exit 1
 
case $1 in --experiments|--remove-kit) ;; *) echo 'Use --experiments or --remove-kit'; exit 2;; esac
umask 077
b=$(mktemp -d /root/board-removed.XXXXXXXX)
save() {
  if [[ -e "$1" || -L "$1" ]]; then
    mkdir -p "$b$(dirname "$1")"
    mv -- "$1" "$b$1"
    echo "Archived $1"
  fi
}
for name in board-onvif.service onvif-server.service; do
  if systemctl cat "$name" 2>/dev/null | grep -E '^ExecStart=/opt/board-onvif/' >/dev/null; then
    systemctl stop "$name"
    systemctl disable "$name" || true
    save "/etc/systemd/system/$name"
  fi
done
for p in /proc/[0-9]*/exe; do
  f=$(readlink "$p" || true)
  case "$f" in
    /opt/board-onvif/onvif-server|/opt/board-onvif/onvif-server-v1)
       kill -TERM "$(basename "$(dirname "$p")")" || true;;
  esac
done
save /opt/board-onvif
if [[ $1 = --remove-kit ]]; then
  systemctl disable --now board-kit-update.timer 2>/dev/null || true
  systemctl stop board-kit-update.service 2>/dev/null || true
  save /etc/systemd/system/board-kit-update.timer
  save /etc/systemd/system/board-kit-update.service
  save /usr/local/lib/board-kit
  save /usr/local/sbin/board-kit
  for unit in board-record.service board-ip.timer board-ip.service board-power.service board-rtsp.service board-mic.socket; do
    if systemctl is-active --quiet "$unit"; then systemctl stop "$unit"; fi
    if systemctl is-enabled --quiet "$unit" 2>/dev/null; then systemctl disable "$unit"; fi
    save "/etc/systemd/system/$unit"
  done
  systemctl stop 'board-mic@*.service' || true
  save /etc/systemd/system/board-mic@.service
  save /etc/systemd/system/board-rtsp.service.d
  save /usr/local/sbin/board-record
  save /usr/local/lib/board-mic
  save /opt/board-rtsp
  save /etc/board-kit
  save /var/lib/board-ip
fi
systemctl daemon-reload
if rmdir "$b" 2>/dev/null; then echo 'No files to archive'; else echo "Backup: $b"; fi
