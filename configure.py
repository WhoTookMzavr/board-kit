from pathlib import Path
import ipaddress, json, secrets, sys
d=Path(sys.argv[1])
raw=sys.argv[2].strip()
ips=[] if raw=='*' else [str(ipaddress.IPv4Network(x.strip(),strict=True)) if '/' in x else str(ipaddress.IPv4Address(x.strip())) for x in raw.split(',')]
password=sys.stdin.read()
if not password or password.startswith(('sha256:', 'argon2:')) or any(ord(x)<32 for x in password):
    sys.exit('Enter a nonempty plain password without control characters or hash prefixes.')
pub=secrets.token_hex(16)
s=Path('server.yml').read_text().replace('@PUB@',pub).replace('@IPS@',json.dumps(ips))
if ips==['127.0.0.1']:
    s=s.replace('0.0.0.0:8554','127.0.0.1:8554')
(d/'publisher').write_text(pub+'\n')
(d/'server.yml').write_text(s.replace('@PASSWORD@',json.dumps(password,ensure_ascii=False)))
