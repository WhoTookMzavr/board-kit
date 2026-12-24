#!/bin/bash
set -euo pipefail
dir=/usr/local/lib/board-kit
d=/opt/board-rtsp
m=/usr/local/lib/board-mic
units=/etc/systemd/system
state=/var/lib/board-kit
install -d -m 700 "$state"
install -d -m 755 "$dir" /usr/local/sbin
tools=(VERSION bootstrap.sh manage.sh check.sh)
activate() {
 install -m 644 wizard.sh zabbix.sh rollback-agent.sh "$dir/"
 install -m 644 "${tools[@]}" "$dir/"
 install -m 755 cli.sh /usr/local/sbin/board-kit
 install -m 644 board-kit-update.{timer,service} "$units/"
 systemctl daemon-reload
 systemctl enable --now board-kit-update.timer
}
healthy() {
 local first='' cur='' i
 for i in {1..25}; do
  sleep 1
  cur=$(stat -c %Y /run/board-stream/frame 2>/dev/null || :)
  if [[ -n $first && -n $cur && $cur -gt $first ]] && systemctl is-active --quiet board-rtsp && [[ -n $(ss -H -ltn 'sport = :8554') ]]; then return 0; fi
  first=$cur
 done
 echo 'Нет подтверждения продвижения кадров или прослушивания 8554' >&2
 return 1
}
restore() {
 local file=$1
 tar -xpf "$file" -C / || return 1
 systemctl daemon-reload || return 1
 systemctl restart board-rtsp || return 1
 healthy
}
case $1 in
activate)
 healthy
 activate
 echo "Автообновление включено. Проверка состояния: board-kit status"
 ;;
apply)
 sha256sum --quiet -c SHA256SUMS
 bash media.sh
 tar xOzf m.tar.gz mediamtx > mediamtx
 chmod 755 mediamtx
 ./mediamtx --validate-conf="$d/server.yml"
 for f in capture *.sh; do bash -n "$f"; done
 systemctl is-active --quiet board-rtsp || exit 1
 if systemctl is-active --quiet board-record; then exit 0; fi
 paths=("$d"/{capture,mediamtx,frames.py,camera.py,LICENSE} "$units"/{board-rtsp.service,board-kit-update.service,board-kit-update.timer} /usr/local/sbin/{board-record,board-kit})
 for f in wizard.sh zabbix.sh rollback-agent.sh; do if [[ -f $dir/$f ]]; then paths+=("$dir/$f"); fi; done
 for f in "${tools[@]}"; do paths+=("$dir/$f"); done
 audio=$(cat "$d/av-mode")
 if [[ $audio == audio ]]; then paths+=("$m"/{mic.py,pcm.py}); fi
 tar -cpf "$state/pending.tar" -C / "${paths[@]#/}"
 fail() {
  trap - EXIT
  echo 'Ошибка обновления, возврат к предыдущей версии' >&2
  cp VERSION "$dir/blocked"
  restore "$state/pending.tar" || echo 'Проверьте службу board-rtsp вручную' >&2
  exit 1
 }
 trap fail EXIT
 systemctl stop board-rtsp
 install -m 755 capture mediamtx "$d/"
 install -m 644 camera.py frames.py "$d/"
 tar xOzf m.tar.gz LICENSE > "$d/LICENSE"
 install -m 755 rec.sh /usr/local/sbin/board-record
 if [[ $audio == audio ]]; then install -m 644 mic.py pcm.py "$m/"; fi
 install -m 644 board-rtsp.service "$units/"
 systemctl daemon-reload
 systemctl start board-rtsp
 healthy
 activate
 mv "$state/pending.tar" "$state/previous.tar"
 trap - EXIT
 echo "Установлена версия $(cat VERSION)"
 ;;
rollback)
 [[ -s $state/previous.tar ]] || { echo 'Нет предыдущей версии'; exit 1; }
 if systemctl is-active --quiet board-record; then exit 1; fi
 cp "$dir/VERSION" "$dir/blocked"
 systemctl stop board-rtsp
 restore "$state/previous.tar"
 mv "$state/previous.tar" "$state/restored.tar"
 ;;
*) exit 2;;
esac
