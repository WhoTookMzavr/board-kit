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
