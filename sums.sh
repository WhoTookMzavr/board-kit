#!/bin/bash
set -eu
export LC_ALL=C
sha256sum VERSION *.sh *.py capture *.service *.timer server.yml zabbix-7.4.json LICENSE-MediaMTX > SHA256SUMS
