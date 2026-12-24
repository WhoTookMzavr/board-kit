#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sha256sum --quiet -c SHA256SUMS
for f in *.sh capture; do bash -n "$f"; done
grep -Ex '[0-9]+\.[0-9]+\.[0-9]+' VERSION
python3 - <<'PY'
import json,pathlib,subprocess,tempfile
for f in pathlib.Path('.').glob('*.py'):
    compile(f.read_bytes(),str(f),'exec')
t=json.load(open('zabbix-7.4.json'))['zabbix_export']['templates'][0]
assert len({i['key'] for i in t['items']})==12
for i in t['items']:
    for trigger in i.get('triggers',[]):
        assert '/'+t['template']+'/'+i['key'] in trigger['expression']
with tempfile.TemporaryDirectory() as d:
    subprocess.run(['python3','configure.py',d,'192.0.2.9'],input=b'test-only',check=True)
    s=(pathlib.Path(d)/'server.yml').read_text()
    assert '["192.0.2.9"]' in s and '@PUB@' not in s and '@PASSWORD@' not in s
PY

# Regression: empty input must not abort, explicit refusal must not consent.
prompt=$(sed -n '/^ while true; do$/,/^ done$/p' zabbix.sh)
test -n "$prompt"
printf '\nYES\n' | bash -eu -c "$prompt"
printf 'да\n' | bash -eu -c "$prompt"
if printf 'no\n' | bash -eu -c "$prompt"; then exit 1; fi
if bash -eu -c "$prompt" </dev/null; then exit 1; fi
test "$(grep -n 'install -m 644 board-rtsp.service' install.sh | cut -d: -f1)" -lt "$(grep -n 'bash zabbix.sh' install.sh | cut -d: -f1)"
source ./desktop.sh
loginctl() {
 if [[ $1 == list-sessions ]]; then printf '%s\n' $sessions; return; fi
 printf 'Active=yes\nRemote=no\nType=wayland\nClass=user\nName=%s\n' "$2"
}
sessions=sample
[[ $(desktop_user) == sample ]]
sessions="sample other"
[[ -z $(desktop_user) ]]
sessions=root
[[ -z $(desktop_user) ]]
sessions=''
[[ -z $(desktop_user) ]]
