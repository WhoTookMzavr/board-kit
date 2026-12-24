#!/bin/bash
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
[[ $EUID = 0 && $(uname -m) == x86_64 ]] || { echo "Требуется root и x86_64"; exit 1; }
repo=WhoTookMzavr/board-kit
base=https://github.com/$repo/releases
dir=/usr/local/lib/board-kit
mode=${1:-install}
[[ $mode == install || $mode == update ]] || exit 2
if [[ $mode == install ]]; then
 log=$(mktemp /root/board-install.XXXXXXXX)
 ln -sfT "$log" /root/board-install.log
 echo "Журнал: /root/board-install.log"
 exec > >(tee -a "$log") 2>&1
 trap 'echo "Ошибка загрузчика, строка $LINENO, код $?" >&2' ERR
fi
tmp=$(mktemp -d /root/kit-download.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
fetch() { curl -q --proto '=https' -fsSL --connect-timeout 10 --max-time 180 --retry 1 "$1" -o "$2"; }
echo "Проверка версии на GitHub"
fetch "$base/latest/download/VERSION" VERSION
v=$(cat VERSION)
[[ $v =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
if [[ $mode == update ]]; then
 exec 8>/run/board-kit.lock
 flock -n 8 || exit 0
 old=$(cat "$dir/VERSION")
 [[ $old != "$v" && $(printf '%s\n' "$old" "$v" | sort -V | tail -1) == "$v" ]] || exit 0
 if [[ -f $dir/blocked && $(cat "$dir/blocked") == "$v" ]]; then exit 0; fi
 if systemctl is-active --quiet board-record; then echo "Обновление отложено до завершения локальной записи"; exit 0; fi
fi
echo "Загрузка и проверка версии $v"
for f in board-kit.tar.gz board-kit.bundle SHA256.txt; do fetch "$base/download/v$v/$f" "$f"; done
grep -Ex '[0-9a-f]{64}  board-kit.tar.gz' SHA256.txt | sha256sum -c -
hash=064954c5d8c7e3b28188eee5b1727b31c411550bc5fefd41aa672d3c761d103a
if [[ ! -x $dir/cosign ]] || ! echo "$hash  $dir/cosign" | sha256sum --quiet -c -; then
 echo "Загрузка Cosign (около 155 МБ). При обрыве повторите установку."
 cache=/var/cache/board-kit
 install -d -m 700 "$cache"
 exec 9>"$cache/download.lock"
 flock -w 10 9
 part=$cache/cosign-2.6.1.part
 url=https://github.com/sigstore/cosign/releases/download/v2.6.1/cosign-linux-amd64
 if ! curl -q --proto '=https' -fL --connect-timeout 20 --speed-limit 512 --speed-time 90 --max-time 1800 -C - "$url" -o "$part"; then
   echo "Ошибка скачивания. Сохранено в $part"; exit 1
 fi
 echo "$hash  $part" | sha256sum -c - || { rm -f "$part"; exit 1; }
 install -d -m 755 "$dir"
 install -m 755 "$part" "$dir/cosign"
 rm -f "$part"
 exec 9>&-
fi
echo "Проверка подписи релиза"
timeout 120 "$dir/cosign" verify-blob --bundle board-kit.bundle --certificate-identity "https://github.com/$repo/.github/workflows/release.yml@refs/heads/main" --certificate-oidc-issuer https://token.actions.githubusercontent.com board-kit.tar.gz
tar xzf board-kit.tar.gz
cd board-kit
cmp VERSION ../VERSION
sha256sum --quiet -c SHA256SUMS
if [[ $mode == install ]]; then bash install.sh </dev/tty; else bash manage.sh apply; fi
