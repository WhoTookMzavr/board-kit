#!/bin/bash
set -eu
hash=654fefeaefacec7af6b439ab918cddef24189111a50a6df23ee29aa0c0c31d13
if [[ ! -f m.tar.gz ]]; then
 curl -q --proto '=https' -fLsS --retry 2 --max-time 240 -o m.tar.gz.part https://github.com/bluenviron/mediamtx/releases/download/v1.22.1/mediamtx_v1.22.1_linux_amd64.tar.gz
 echo "$hash  m.tar.gz.part" | sha256sum -c -
 mv m.tar.gz.part m.tar.gz
fi
echo "$hash  m.tar.gz" | sha256sum -c -
