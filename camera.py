import os, ctypes as c, pathlib, sys
def find_camera():
    choices = []
    for node in pathlib.Path('/sys/class/video4linux').glob('video*'):
        try:
            if (node/'index').read_text().strip() != '0':
                continue
            dev = (node/'device').resolve()
            usb = next((p for p in (dev, *dev.parents) if (p/'idVendor').exists()), None)
            if not usb:
                continue
            ids = ':'.join((usb/k).read_text().strip() for k in ('idVendor','idProduct'))
            model = {'2aad:6373':'c11','1ff7:0508':'cvt'}.get(ids)
            if model:
                choices.append((model, '/dev/'+node.name))
        except OSError:
            continue
    if len(choices) != 1:
        sys.exit('Expected one supported camera (C11 or CVT), found: '+str(choices))
    return choices[0]

profile, device = find_camera()
if sys.argv[1:] == ['detect']:
    print(profile, device)
    sys.exit(0)
if len(sys.argv)==1:
    print(profile)
    sys.exit(0)
if profile!='c11' or sys.argv[1]!='wide':
    sys.exit('Refusing proprietary control on this camera')
class Q(c.Structure):
    _fields_ = [('unit',c.c_uint8),('selector',c.c_uint8),('query',c.c_uint8),
                ('size',c.c_uint16),('data',c.POINTER(c.c_uint8))]
lib = c.CDLL(None,use_errno=True)
fd = os.open(device,os.O_RDWR)
def query(op,val=0):
    buf=(c.c_uint8*1)(val)
    q=Q(4,2,op,1,buf)
    if lib.ioctl(fd,c.c_ulong(0xc0007521 | (c.sizeof(Q)<<16)),c.byref(q))<0:
        raise OSError(c.get_errno(),os.strerror(c.get_errno()))
    return buf[0]
if query(0x82)!=0 or query(0x83)!=1:
    sys.exit('Unexpected framing range')
query(1,0)
if query(0x81)!=0:
    sys.exit('Auto-framing still active')
os.close(fd)
print('Auto-framing off')
