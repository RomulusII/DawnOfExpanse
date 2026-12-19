# Ay kaynak TIFF'lerini PNG'ye cevirir (docs/uzay-kaynaklari.md). Pillow
# gerektirmez: LZW (tahminci 2) ve sikistirmasiz 16 bit TIFF okur.
#   cd art_src/space && python ../../tools/tif2png.py
import struct, zlib, sys
def tags_of(d):
    off=struct.unpack('<I',d[4:8])[0]; n=struct.unpack('<H',d[off:off+2])[0]; t={}
    for i in range(n):
        tg,ty,c,v=struct.unpack('<HHII',d[off+2+i*12:off+14+i*12])
        if ty not in (3,4): continue
        if c>1 or (ty==3 and c>2):
            sz={3:2,4:4}[ty]; raw=d[v:v+sz*c] if sz*c>4 else d[off+10+i*12:off+14+i*12]
            v=list(struct.unpack('<'+('H' if sz==2 else 'I')*c,raw))
        elif ty==3: v=v&0xffff
        t[tg]=v
    return t
def lzw(data):
    out=bytearray(); tab=[bytes([i]) for i in range(256)]+[b'',b'']
    bitpos=0; w=9; prev=None; n=len(data)*8
    while bitpos+w<=n:
        byte=bitpos>>3; chunk=int.from_bytes(data[byte:byte+3].ljust(3,b'\0'),'big')
        code=(chunk>>(24-(bitpos&7)-w))&((1<<w)-1); bitpos+=w
        if code==256: tab=tab[:258]; w=9; prev=None; continue
        if code==257: break
        if prev is None: e=tab[code]; out+=e; prev=e; continue
        e=tab[code] if code<len(tab) else prev+prev[:1]
        out+=e; tab.append(prev+e[:1]); prev=e
        if len(tab)+1>=(1<<w) and w<12: w+=1
    return bytes(out)
def png(path,w,h,ch,rows):
    raw=b''.join(b'\0'+r for r in rows)
    def chunk(t,b): return struct.pack('>I',len(b))+t+b+struct.pack('>I',zlib.crc32(t+b)&0xffffffff)
    ct={1:0,3:2}[ch]
    open(path,'wb').write(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,ct,0,0,0))+chunk(b'IDAT',zlib.compress(raw,6))+chunk(b'IEND',b''))
for f,out in [('lroc_color_poles_2k.tif','moon_color_src.png'),('ldem_4_uint.tif','moon_height_src.png')]:
    d=open(f,'rb').read(); t=tags_of(d)
    w,h=t[256],t[257]; spp=t.get(277,1); bps=t[258] if isinstance(t[258],int) else t[258][0]
    offs=t[273] if isinstance(t[273],list) else [t[273]]; cnts=t[279] if isinstance(t[279],list) else [t[279]]
    comp=t.get(259,1); pred=t.get(317,1)
    buf=bytearray()
    for o,c in zip(offs,cnts):
        s=d[o:o+c]; buf+=lzw(s) if comp==5 else s
    stride=w*spp*bps//8
    rows=[]
    if bps==8:
        for y in range(h):
            r=bytearray(buf[y*stride:(y+1)*stride])
            if pred==2:
                for i in range(spp,len(r)): r[i]=(r[i]+r[i-spp])&255
            rows.append(bytes(r))
    else:
        vals=struct.unpack('<%dH'%(w*h),bytes(buf[:w*h*2]))
        lo,hi=min(vals),max(vals); print('height range',lo,hi)
        for y in range(h):
            rows.append(bytes(int((v-lo)*255/(hi-lo)) for v in vals[y*w:(y+1)*w]))
    png(out,w,h,spp,rows); print(out,w,h,spp,bps,len(buf))
