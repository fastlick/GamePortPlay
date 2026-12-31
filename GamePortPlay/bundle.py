import sys,plistlib,struct,zlib,math
from pathlib import Path
root=Path(sys.argv[1])
def save(file,values):
    (root/file).write_bytes(plistlib.dumps(values))
save('PrivacyInfo.xcprivacy',dict(NSPrivacyTracking=False,NSPrivacyCollectedDataTypes=[],NSPrivacyAccessedAPITypes=[
    dict(NSPrivacyAccessedAPIType='NSPrivacyAccessedAPICategory'+category,NSPrivacyAccessedAPITypeReasons=[reason])
    for category,reason in [('UserDefaults','CA92.1'),('DiskSpace','E174.1')]]))
def chunk(t,d):
    return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))
for scale in (1,):
    n=1024
    body=bytearray()
    for j in range(n):
        body.append(0)
        for i in range(n):
            x=(i+.5)/n-.5; y=(j+.5)/n-.5
            r=math.hypot(x,y)
            color=(9,18+int((x+.5)*12),37+int((.5-y)*30))
            if .256<r<.35 and not (x>0 and -.15<y<.01) or .112<x<.34 and .01<y<.10:
                color=(71,238,192)
            if x>-.09 and x<.15-abs(y)*1.55:color=(239,255,254)
            body.extend(color)
    (root/'AppIcon.png').write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',n,n,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(body))+chunk(b'IEND',b''))

