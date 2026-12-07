"""Generate an original antialiased coordinate-curve icon using the standard library."""
import math, struct, zlib
from pathlib import Path
import tempfile, subprocess
def chunk(tag,b):
    return struct.pack('>I',len(b))+tag+b+struct.pack('>I',zlib.crc32(tag+b)&0xffffffff)
with tempfile.TemporaryDirectory() as d:
    folder=Path(d)/'Wave.iconset';folder.mkdir()
    for size in (16,32,128,256,512):
        for factor in (1,2):
            n=size*factor; rows=bytearray()
            for y in range(n):
                rows.append(0)
                for x in range(n):
                    a,b=(x+.5)/n,(y+.5)/n
                    dist=math.hypot(max(.2-a,a-.8,0),max(.2-b,b-.8,0))
                    wave=.52-.19*math.sin(2*math.pi*(a-.13))*math.sin(math.pi*a)
                    k=max(0,min(1,(.016-abs(b-wave))*n)) if .13<a<.89 else 0
                    dot=math.hypot(a-.68,b-(.52-.19*math.sin(2*math.pi*.55)*math.sin(math.pi*.68)))<.043
                    rows.extend((*([220,156,76] if dot else [int(v+(245-v)*k) for v in (27,79,72)]),int(255*max(0,min(1,(.16-dist)*n)))))
            data=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',n,n,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(rows))+chunk(b'IEND',b'')
            (folder/f'icon_{size}x{size}{"@2x" if factor==2 else ""}.png').write_bytes(data)
    blocks=bytearray()
    for size,tag in [(128,b'ic07'),(256,b'ic08'),(512,b'ic09'),(1024,b'ic10')]:
        file=folder/(f'icon_{size}x{size}.png' if size<1024 else 'icon_512x512@2x.png')
        data=file.read_bytes();blocks.extend(tag+struct.pack('>I',len(data)+8)+data)
    Path('Icon.icns').write_bytes(b'icns'+struct.pack('>I',len(blocks)+8)+blocks)
