#!/usr/bin/python3
# Keep the FFmpeg socket fed even if the desktop session or USB microphone goes away.
import collections, os, subprocess, sys, threading, time
from pathlib import Path
SIZE=1920
silence=bytes(SIZE)
queue=collections.deque(maxlen=15)
def log(*msg): print(*msg,file=sys.stderr,flush=True)
def capture():
    while True:
        proc=None
        try:
            src=subprocess.check_output([sys.executable,str(Path(__file__).with_name('mic.py')),os.getenv('MIC_SOURCE','')],
                timeout=6,universal_newlines=True).strip()
            log('Selected microphone',src)
            proc=subprocess.Popen(['parec','--raw','--device='+src,'--format=s16le','--rate=48000','--channels=1',
                '--latency-msec=100','--process-time-msec=20'],stdout=subprocess.PIPE,bufsize=0)
            import select
            buf=b''
            while True:
                if not select.select([proc.stdout],[],[],3)[0]: raise IOError('parec stalled')
                part=os.read(proc.stdout.fileno(),SIZE-len(buf))
                if not part: raise IOError('parec ended')
                buf+=part
                if len(buf)==SIZE:
                    queue.append(buf);buf=b''
        except Exception as e: log('Mic retry in 5s:',e)
        finally:
            if proc and proc.poll() is None:
                proc.kill();proc.wait()
        time.sleep(5)

def feed(write):
    threading.Thread(target=capture,daemon=True).start()
    due=time.monotonic()
    ready=False
    while True:
        if not ready and len(queue)>=5:
            ready=True;log('Microphone data resumed')
        if ready and not queue:
            ready=False;log('No PCM, sending silence')
        write(queue.popleft() if ready else silence)
        due+=.020
        delay=due-time.monotonic()
        if delay>0: time.sleep(delay)
        elif delay<-.3: due=time.monotonic()
if __name__=='__main__':
    try: feed(lambda chunk: sys.stdout.buffer.write(chunk) and sys.stdout.buffer.flush())
    except (BrokenPipeError,ConnectionResetError): os._exit(0)
