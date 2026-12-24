import os, re, subprocess, sys, time

def pulse(*args):
    return subprocess.check_output(['pactl', *args], universal_newlines=True)

def inputs():
    return [r.split()[1] for r in pulse('list','short','sources').splitlines()
            if len(r.split()) > 1 and not r.split()[1].endswith('.monitor')]

def choose(names):
    patterns=('usb-Noke_NK-', 'TOUCHDEVICE') if os.getenv('BOARD_PROFILE')=='c11' else ('TOUCHDEVICE','usb-Noke_NK-')
    for pattern in patterns+('usb-C-Media', 'alsa_input.usb-', 'alsa_input.'):
        matches = [s for s in names if pattern.lower() in s.lower()]
        if matches:
            if len(matches) > 1:
                sys.exit('Ambiguous microphones. Set MIC_SOURCE to one of '+str(matches))
            return matches[0]
    if len(names)==1:
        return names[0]
    sys.exit('No unique microphone: '+str(names))

cards = pulse('list','cards')
for block in re.split(r'(?m)^Card #',cards):
    name = re.search(r'(?m)^\s*Name: (alsa_card\.usb-\S+)',block)
    if not name or not re.search(r'Active Profile:\s*off\b',block):
        continue
    profiles = re.findall(r'(?m)^\s*(input:[\w.-]+): .*sources: [1-9].*available: (?:yes|unknown)',block)
    for profile in ('input:analog-stereo','input:mono-fallback'):
        if profile in profiles:
            pulse('set-card-profile',name.group(1),profile)
            time.sleep(.5)
            break
names = inputs()
source = sys.argv[1] if len(sys.argv)>1 and sys.argv[1] else choose(names)
if source not in names or not re.fullmatch(r'[a-zA-Z0-9_.:-]+',source):
    sys.exit('Unavailable microphone. Choices: '+str(names))
print(source)
