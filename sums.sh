#!/bin/bash
set -eu
export LC_ALL=C
sha256sum VERSION *.sh *.py capture *.service *.timer *.yml *.json LICENSE-MediaMTX > SHA256SUMS
