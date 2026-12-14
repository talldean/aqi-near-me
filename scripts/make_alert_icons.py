# Makes the AQI Alert icons from launcher_icon.png: the green center becomes
# the EPA category color, and see-through pixels become black (notification
# icons are drawn without transparency). Pure Python, no packages.
# Usage: python3 scripts/make_alert_icons.py resources/drawables/launcher_icon.png resources/drawables
# Recolor the launcher icon's green center for each alert category.
import sys,struct,zlib
src,outdir=sys.argv[1],sys.argv[2]
d=open(src,'rb').read(); i=8; idat=b''
while i<len(d):
    n,=struct.unpack('>I',d[i:i+4]); t=d[i+4:i+8]; c=d[i+8:i+8+n]; i+=12+n
    if t==b'IHDR': W,H=struct.unpack('>II',c[:8])
    elif t==b'IDAT': idat+=c
raw=zlib.decompress(idat); bpp=4; stride=W*bpp; rows=[]; prev=bytearray(stride); p=0
for y in range(H):
    f=raw[p]; line=bytearray(raw[p+1:p+1+stride]); p+=1+stride
    for x in range(stride):
        a=line[x-bpp] if x>=bpp else 0; b=prev[x]; c=prev[x-bpp] if x>=bpp else 0
        if f==1: line[x]=(line[x]+a)&255
        elif f==2: line[x]=(line[x]+b)&255
        elif f==3: line[x]=(line[x]+(a+b)//2)&255
        elif f==4:
            pa,pb,pc=abs(b-c),abs(a-c),abs(a+b-2*c)
            pr=a if pa<=pb and pa<=pc else (b if pb<=pc else c); line[x]=(line[x]+pr)&255
    rows.append(line); prev=line
cx,cy=(W-1)/2,(H-1)/2
# center disc radius: the green pixels nearest the middle
def isgreen(px): return px[1]>150 and px[0]<80 and px[2]<80
r_in=0
for x in range(int(cx),W):
    if isgreen(rows[int(cy)][x*4:x*4+3]): r_in=x-cx
    else: break
print('size',W,H,'center radius',r_in)
def png(rows,path):
    raw=b''.join(b'\x00'+bytes(r) for r in rows)
    ch=lambda t,c: struct.pack('>I',len(c))+t+c+struct.pack('>I',zlib.crc32(t+c)&0xffffffff)
    open(path,'wb').write(b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',W,H,8,6,0,0,0))+ch(b'IDAT',zlib.compress(raw,9))+ch(b'IEND',b''))
for name,hexc in [('alert_good','00E400'),('alert_moderate','FFFF00'),('alert_sensitive','FF7E00'),('alert_unhealthy','FF0000'),('alert_very_unhealthy','8F3F97'),('alert_hazardous','7E0023')]:
    col=bytes.fromhex(hexc); out=[bytearray(r) for r in rows]
    # notification icons lose transparency (drawn white), and the alert
    # screen is black, so make see-through pixels opaque black
    for y in range(H):
        for x in range(W):
            if out[y][x*4+3]==0: out[y][x*4:x*4+4]=b'\x00\x00\x00\xff'
    for y in range(H):
        for x in range(W):
            if ((x-cx)**2+(y-cy)**2)**0.5<=r_in+1.5 and isgreen(out[y][x*4:x*4+3]):
                out[y][x*4:x*4+3]=col
    png(out,f'{outdir}/{name}.png')
