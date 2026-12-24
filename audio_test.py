import array, math, subprocess, sys
src=sys.argv[1]
cmd=['parec','--raw','--device='+src,'--format=s16le','--rate=48000','--channels=1']
with subprocess.Popen(cmd,stdout=subprocess.PIPE) as p:
    data=p.stdout.read(384000)
    if p.poll() is None:
        p.terminate()
    p.wait()
if len(data)!=384000:
    sys.exit('Incomplete capture. Check the logged-in user, PulseAudio and USB connection.')
peak=max(map(abs,array.array('h',data)))
if not peak:
    print('Four seconds of digital silence on '+src,flush=True)
    for arg in ('get-source-mute','get-source-volume'):
        subprocess.call(['pactl',arg,src])
    print('If muted, unmute the selected input in desktop sound settings. Check the board privacy switch and hardware capture level. Speak during the test and retry.')
    sys.exit(1)
print('Peak %.1f dBFS'% (20*math.log10(peak/32768)))
