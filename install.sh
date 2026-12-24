#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $EUID = 0 && $(uname -m) = x86_64 ]] || { echo "Run as root on x86_64"; exit 1; }
exec 8>/run/board-kit.lock
flock -n 8 || { echo "Установка или обновление уже выполняется"; exit 1; }
stage() { phase=$1; echo "$phase"; }
trap 'echo "Ошибка: $phase, строка $LINENO, код $?" >&2' ERR
stage "1/6. Зависимости и MediaMTX"
work=$(mktemp -d /root/board-stage.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
d=/opt/board-rtsp
units=/etc/systemd/system
sha256sum --quiet -c SHA256SUMS
bash media.sh
for f in capture *.sh; do bash -n "$f"; done
if systemctl is-active --quiet board-record; then echo "Stop local recording first: systemctl stop board-record"; exit 1; fi
if ! command -v ffmpeg >/dev/null; then dnf -y install ffmpeg; fi
mode=${1:-audio}
codec=${AUDIO_CODEC:-pcmu}
case $codec in pcma|pcmu|aac) ;; *) exit 1;; esac
case $mode in audio|video) ;; *) exit 1;; esac
if [[ $mode == audio ]] && { ! command -v pactl >/dev/null || ! command -v parec >/dev/null; }; then
 dnf -y install pulseaudio-utils
fi
stage "2/6. Поиск камеры и параметры панели"
detected=$(python3 camera.py detect)
source ./wizard.sh
read -r profile device <<< "$detected"
for cmd in ip python3 ss ffmpeg systemctl runuser timeout sha256sum tar; do command -v "$cmd" >/dev/null || { echo "Missing $cmd"; exit 1; }; done
ffmpeg -encoders 2>/dev/null | grep -w libx264 >/dev/null || { echo "Missing libx264"; exit 1; }
echo '654fefeaefacec7af6b439ab918cddef24189111a50a6df23ee29aa0c0c31d13  m.tar.gz' | sha256sum -c -
old_active=0
if systemctl is-active -q board-rtsp; then old_active=1; fi
backup=$(mktemp -d /root/board-backup.XXXXXXXX)
mkdir "$backup/units"
for entry in board-rtsp.service board-rtsp.service.d board-mic.socket board-mic@.service board-record.service board-power.service board-ip.service board-ip.timer; do
 if [[ -e $units/$entry ]]; then cp -a "$units/$entry" "$backup/units/"; fi
done
for item in "$d" /usr/local/sbin/board-record /usr/local/lib/board-mic /etc/board-kit; do
 if [[ -e $item ]]; then cp -a "$item" "$backup/"; fi
done
echo "Backup: $backup"
trap 'rm -rf "$work"; if ((old_active)); then systemctl daemon-reload; systemctl start board-rtsp || true; fi' EXIT
if ((old_active)); then systemctl stop board-rtsp; fi
if systemctl is-active -q board-mic.socket; then systemctl stop board-mic.socket; fi
listeners=$(ss -H -ltn 'sport = :8554')
if [[ -n $listeners ]]; then
 ss -ltnp 'sport = :8554'
 echo "Stop the old stream first. If reinstalling, systemctl stop board-rtsp"
 exit 1
fi
stage "3/6. Проверка видео и микрофона"
echo "Detected $profile on $device"
fps=30
vm=standard
if [[ $profile == cvt ]]; then
 fps=25
 if [[ -f $d/video-mode && $(cat "$d/video-mode") == native ]]; then vm=native; fi
 read -rp "Режим видео [$vm] (standard 1080p15 или native H264 1080p25): " choice
 vm=${choice:-$vm}
fi
case $vm in
 standard) fmt=mjpeg;;
 native) fmt=h264;;
 *) exit 1;;
esac
echo "Testing camera for 3 seconds, no files saved."
timeout 15 ffmpeg -nostdin -hide_banner -loglevel error -xerror -f v4l2 -input_format "$fmt" -video_size 1920x1080 -framerate "$fps" -i "$device" -vf "setpts=N/($fps*TB)" -frames:v "$((fps*3))" -f null - || { echo "Camera test failed. Check fuser -v $device or try standard mode"; exit 1; }
units=/etc/systemd/system
sock=/run/board-mic.sock
tmp=$work
if [[ $mode == audio ]]; then
  source ./desktop.sh
  guess=${DESKTOP_USER:-$(desktop_user)}
  while true; do
    read -rp "Пользователь рабочего стола${guess:+ [$guess]}: " selection
    u=${selection:-$guess}
    if [[ $u =~ ^[a-zA-Z_][a-zA-Z_0-9-]*$ ]] && uidnum=$(id -u "$u" 2>/dev/null) && ((uidnum>0)); then break; fi
    echo "Введите имя существующего пользователя графической сессии, кроме root."
  done
  pulse=(runuser -u "$u" -- env XDG_RUNTIME_DIR="/run/user/$uidnum" PULSE_SERVER="unix:/run/user/$uidnum/pulse/native")
  for c in pactl parec ffmpeg timeout; do command -v "$c" >/dev/null || { echo "Missing $c"; exit 1; }; done
  ffmpeg -protocols 2>/dev/null | grep -w unix >/dev/null || { echo "FFmpeg needs unix protocol"; exit 1; }
  [[ ${MIC_SOURCE:-} =~ ^[a-zA-Z0-9_.:-]*$ ]] || exit 1
  if src=$("${pulse[@]}" LC_ALL=C BOARD_PROFILE="$profile" python3 - "${MIC_SOURCE:-}" < mic.py); then
    echo "Selected microphone: $src. Говорите 4 секунды."
    timeout 10 "${pulse[@]}" LC_ALL=C python3 - "$src" < audio_test.py || echo "Warning: check microphone, video will continue."
  else
    echo "No microphone ready. Silence until the selected user's PulseAudio source is available."
  fi
elif [[ $mode != video ]]; then exit 1; fi

stage "4/6. Доступ к RTSP и установка службы"
umask 077
tar xOf m.tar.gz mediamtx >"$work/mediamtx"
chmod 700 "$work/mediamtx"
set +x
while true; do
 read -rp 'Дополнительные IP/CIDR через запятую (Enter = только регистратор): ' ips
 IFS= read -rsp 'Пароль RTSP admin (латиница, цифры, . _ -): ' pass; echo
 IFS= read -rsp 'Повторите пароль: ' again; echo
 if [[ -z $pass || $pass != "$again" ]]; then echo "Пароли пусты или не совпадают"; continue; fi
 if printf '%s' "$pass" | python3 configure.py "$work" "$nvr${ips:+,$ips}" && "$work/mediamtx" --validate-conf="$work/server.yml"; then break; fi
 echo 'Invalid configuration. Check the network and password characters. Retry or press Ctrl+C.'
done
unset pass again
getent group video >/dev/null
id boardrtsp >/dev/null 2>&1 || useradd -r -U -M -s /sbin/nologin boardrtsp
install -d -o root -g boardrtsp -m 750 "$d"
install -m 755 "$work/mediamtx" capture "$d/"
install -m 644 camera.py frames.py "$d/"
rm -f "$units/board-rtsp.service.d/mic.conf"
if [[ $mode == audio ]]; then
 install -d -m 755 /usr/local/lib/board-mic
 install -m 644 pcm.py mic.py /usr/local/lib/board-mic/
fi
tar xOf m.tar.gz LICENSE > "$d/LICENSE"
rm -f "$d/viewer" "$d/nvr"
install -g boardrtsp -m 640 "$work/publisher" "$d/"
echo "$codec" > "$d/audio-codec"
chmod 644 "$d/audio-codec"
install -g boardrtsp -m 640 "$work/server.yml" "$d/"
echo "$profile" > "$d/profile"
chmod 644 "$d/profile"
install -m 644 board-rtsp.service /etc/systemd/system/
echo "$vm" > "$d/video-mode"
echo "$mode" > "$d/av-mode"
chmod 644 "$d/video-mode" "$d/av-mode"
umask 022
mkdir -p "$units/board-rtsp.service.d"
if [[ $mode == audio ]]; then
cat > "$units/board-mic.socket" <<EOF
[Unit]
PartOf=board-rtsp.service
[Socket]
ListenStream=$sock
SocketUser=boardrtsp
SocketMode=0600
Accept=yes
RemoveOnStop=yes
EOF
cat > "$units/board-mic@.service" <<EOF
[Unit]
PartOf=board-rtsp.service
[Service]
User=$u
Environment=XDG_RUNTIME_DIR=/run/user/$uidnum
Environment=PULSE_SERVER=unix:/run/user/$uidnum/pulse/native
Environment=LC_ALL=C
Environment=BOARD_PROFILE=$profile
Environment=MIC_SOURCE=${MIC_SOURCE:-}
ExecStart=/usr/bin/python3 /usr/local/lib/board-mic/pcm.py
StandardInput=socket
StandardOutput=socket
StandardError=journal
NoNewPrivileges=yes
EOF
cat > "$units/board-rtsp.service.d/mic.conf" <<EOF
[Unit]
Requires=board-mic.socket
After=board-mic.socket
EOF
else
 rm -f "$units/board-rtsp.service.d/mic.conf" "$units/board-mic.socket" "$units/board-mic@.service"
fi
stage "5/6. Запуск board-rtsp"
bash rec.sh
systemctl daemon-reload
systemctl enable board-rtsp.service
systemctl restart board-rtsp.service
old_active=0
sleep 3
systemctl is-active board-rtsp.service

ss -H -ltn 'sport = :8554' | grep -q . || { echo "No RTSP listener. Check journalctl -u board-rtsp"; exit 1; }
echo "Installed $profile / $vm / $mode / $codec. Check journalctl -u board-rtsp. Local recording manual."
bash manage.sh activate
echo "RTSP установлен, порт и продвижение кадров проверены."
stage "6/6. Настройка Zabbix"
if bash zabbix.sh; then
 bash check.sh
 echo "Установка завершена. Проверьте видео на регистраторе и данные на сервере."
else
 echo "RTSP работает. Ошибка настройки Zabbix. Повторить только этот этап: board-kit monitor" >&2
 exit 2
fi
grep -E '^(rtspAddress:|  - user:|    ips:)' "$d/server.yml" || true
