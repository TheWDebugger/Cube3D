import math,subprocess,shutil
CA=shutil.which('ca65') or '/home/claude/cc65/bin/ca65'; LD=shutil.which('ld65') or '/home/claude/cc65/bin/ld65'
W,H,COLS,ROWS=112,104,14,13
out=[]
def tab(name,vals):
    out.append(name+':'); vals=list(vals)
    for i in range(0,len(vals),16): out.append('  .byte '+','.join(str(int(v)&255) for v in vals[i:i+16]))
q=[(n-256)**2//4 for n in range(512)]
out.append('.align 256')
tab('sqlo',q); tab('sqhi',[v>>8 for v in q])
tab('sintab',[round(127*math.sin(a*math.tau/256)) for a in range(256)])
tab('persp',[round(128*165/(160+(z if z<128 else z-256))) if (z<64 or z>192) else 132 for z in range(256)])
tab('collo',[(x>>3)*H for x in range(W)]); tab('colhi',[((x>>3)*H)>>8 for x in range(W)])
tab('pixmask',[0x80>>(x&7) for x in range(W)])

# ---- shapes (centrally symmetric ones list each vertex's opposite in the second half) ----
def edges_by_len(v):
    d=lambda a,b:sum((i-j)**2 for i,j in zip(v[a],v[b]))
    m=min(d(a,b) for a in range(len(v)) for b in range(a+1,len(v)))
    return [(a,b) for a in range(len(v)) for b in range(a+1,len(v)) if d(a,b)<m*1.08]
S=[]
def add(name,v,e,rate,sym=True):
    if sym:
        half=[];opp=[]
        for i,p in enumerate(v):
            n=tuple(-c for c in p)
            if i in half or i in opp: continue
            j=min(range(len(v)),key=lambda j:sum((a-b)**2 for a,b in zip(v[j],n)))
            assert max(abs(a-b) for a,b in zip(v[j],n))<=1 and j not in half+opp
            half.append(i);opp.append(j)
        order=half+opp; new={o:i for i,o in enumerate(order)}
        v=[v[i] for i in order]; e=[(new[a],new[b]) for a,b in e]
    S.append((name,v,e,rate,sym))
c=[(x,y,z) for x in(-24,24) for y in(-24,24) for z in(-24,24)]
add('CUBE',c,edges_by_len(c),2)
add('PYRAMID',[(-28,22,-28),(28,22,-28),(28,22,28),(-28,22,28),(0,-34,0)],
    [(0,1),(1,2),(2,3),(3,0),(0,4),(1,4),(2,4),(3,4)],2,False)
o=[(40,0,0),(-40,0,0),(0,40,0),(0,-40,0),(0,0,40),(0,0,-40)]
add('OCTAHEDRON',o,edges_by_len(o),2)
f=(1+5**.5)/2;ic=[]
for a in(-1,1):
    for b in(-f,f): ic+=[(0,a*22,b*22),(a*22,b*22,0),(b*22,0,a*22)]
ic=[tuple(round(i) for i in t) for t in ic]
add('ICOSAHEDRON',ic,edges_by_len(ic),3)
tv=[];te=[];N,M=8,4
for i in range(N):
    for j in range(M):
        u=i*math.tau/N; w=j*math.tau/M; R=30+12*math.cos(w)
        tv.append((round(R*math.cos(u)),round(12*math.sin(w)),round(R*math.sin(u))))
        te+=[(i*M+j,((i+1)%N)*M+j),(i*M+j,i*M+(j+1)%M)]
add('TORUS',tv,te,4)
out.append('NSHAPES = %d'%len(S))
tab('nedges',[len(s[2]) for s in S]); tab('rates',[s[3] for s in S]); tab('issym',[int(s[4]) for s in S])
tab('ncalc',[len(s[1])//2 if s[4] else len(s[1]) for s in S])
for label,idx in(('vx',0),('vy',1),('vz',2)):
    for i,s in enumerate(S): tab(f'{label}{i}',[t[idx] for t in s[1]])
    out.append(f'{label}_lo: .byte '+','.join(f'<{label}{i}' for i in range(len(S))))
    out.append(f'{label}_hi: .byte '+','.join(f'>{label}{i}' for i in range(len(S))))
for i,s in enumerate(S): tab(f'ed{i}',[x for pr in s[2] for x in pr])
out.append('ed_lo: .byte '+','.join(f'<ed{i}' for i in range(len(S))))
out.append('ed_hi: .byte '+','.join(f'>ed{i}' for i in range(len(S))))

font={'A':'0E11111F111111','B':'1E11111E11111E','C':'0E11101010110E','D':'1E11111111111E','E':'1F10101E10101F',
'H':'1111111F111111','I':'0E04040404040E','M':'111B1515111111','N':'11191513111111','O':'0E11111111110E',
'P':'1E11111E101010','R':'1E11111E141211','S':'0F10100E01011E','T':'1F040404040404','U':'1111111111110E','Y':'11110A04040404'}
codes={' ':224};glyphs=[]
for i,(ch,h) in enumerate(font.items()):
    codes[ch]=225+i; glyphs+=list(bytes((b<<2)&255 for b in bytes.fromhex(h)))+[0]
tab('glyphs',glyphs); out.append('NGLYPH = %d'%len(font))
tab('names',[codes[c] for s in S for c in s[0].center(11)])
open('tables.inc','w').write('\n'.join(out)+'\n')

# ---- unrolled upload routines: buffer k -> CHR bit plane k ----
up=[]
for k in range(2):
    base=0x6000+k*0x800
    up.append(f'.segment "UP{k}"\nupload{k}:')
    for t in range(COLS*ROWS):
        if t==84:      # by now we are inside vblank: swap the visible plane
            up.append('  lda #$3F\n  sta $2006\n  lda #$00\n  sta $2006')
            for col in ([0x0F,0x30,0x0F,0x30],[0x0F,0x0F,0x30,0x30])[k]: up.append(f'  lda #{col}\n  sta $2007')
        a=t*16+k*8
        up.append(f'  lda #{a>>8}\n  sta $2006\n  lda #{a&255}\n  sta $2006')
        for i in range(8): up.append(f'  lda {base+t*8+i}\n  sta $2007')
    up.append('  lda #$22\n  sta $2006\n  lda #$EA\n  sta $2006\n  ldy shape\n  lda times11,y\n  tay')
    for i in range(11): up.append(f'  lda names+{i},y\n  sta $2007')
    up.append('  rts')
open('upload.inc','w').write('\n'.join(up)+'\n')
subprocess.run([CA,'-g','main.s','-o','main.o'],check=True)
subprocess.run([LD,'-C','nes.cfg','main.o','-o','Cube3D.nes','-m','map.txt','-Ln','labels.txt'],check=True)
