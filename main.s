; NES real-time wireframe 3D. MMC3 (TGROM-style): 64K PRG, 8K CHR-RAM, 8K PRG-RAM
.segment "HEADER"
  .byte "NES",$1A,4,0,$40,0, 1
.segment "MUSIC0"
  .incbin "music.bin", 0, $4000
.segment "MUSIC1"
  .incbin "music.bin", $4000, $2000
.segment "MUSIC2"
  .incbin "music.bin", $6000
MUSIC_INIT = $8000
MUSIC_PLAY = $803A

BUF0 = $6000          ; 14 columns x 104 rows, stored column by column
BUF1 = $6800
COLH = 104
LATCH_UP = 129
LATCH_FULL = 240

.zeropage
.res 16               ; music driver
frames: .res 1
since:  .res 1        ; video frames since the picture last changed
rate:   .res 1        ; video frames per picture for the current shape
ready:  .res 1
upk:    .res 1        ; which buffer / bit plane is uploaded next
drawk:  .res 1
shape:  .res 1
spin:   .res 1
holdpad: .res 1
npad:   .res 1
pressed: .res 1
tmp:    .res 1
axl: .res 1
ax_: .res 1
ayl: .res 1
ay_: .res 1
azl: .res 1
az_: .res 1
sinx: .res 1
cosx: .res 1
siny: .res 1
cosy: .res 1
sinz: .res 1
cosz: .res 1
px: .res 1
py: .res 1
pz: .res 1
m1: .res 1
m2: .res 1
msign: .res 1
prod: .res 2
acc:  .res 2
mat:  .res 9          ; rotated basis vectors, biased by $80
p1l: .res 2
p2l: .res 2
p1h: .res 2
p2h: .res 2
sumx: .res 2
sumy: .res 2
sumz: .res 2
vi: .res 1
nc: .res 1
vpx: .res 2
vpy: .res 2
vpz: .res 2
edp: .res 2
ecount: .res 1
x0: .res 1
y0: .res 1
x1: .res 1
y1: .res 1
dx: .res 1
dy: .res 1
err: .res 1
mask: .res 1
ptr: .res 2

scrx = $0300
scry = $0340

.include "upload.inc"

.segment "CODE"
.include "tables.inc"
times11: .byte 0,11,22,33,44

.macro mmc reg, val
  lda #reg
  sta $8000
  lda #val
  sta $8001
.endmacro

reset:
  sei
  cld
  ldx #$40
  stx $4017
  ldx #$FF
  txs
  inx
  stx $2000
  stx $2001
  stx $4010
  stx $E000
  mmc 0, 0
  mmc 1, 2
  mmc 2, 4
  mmc 3, 5
  mmc 4, 6
  mmc 5, 7
  mmc 6, 0
  mmc 7, 1
  lda #0
  sta $A000           ; vertical mirroring
  lda #$80
  sta $A001           ; PRG-RAM on
  bit $2002
: bit $2002
  bpl :-
  lda #0
  tax
: sta $00,x
  sta $0300,x
.repeat 16, p
  sta BUF0+p*256,x
.endrepeat
  inx
  bne :-
: bit $2002
  bpl :-
  sta $2006
  sta $2006
  ldy #$30
: sta $2007
  inx
  bne :-
  dey
  bne :-
  lda #$3F
  sta $2006
  lda #$00
  sta $2006
  lda #$0F
  ldx #32
: sta $2007
  dex
  bne :-
  lda #$3F
  sta $2006
  lda #$01
  sta $2006
  lda #$30            ; plane 0 visible at start
  sta $2007
  lda #$0F
  sta $2007
  lda #$30
  sta $2007
  lda #$0E
  sta $2006
  lda #$10
  sta $2006
  ldx #0
  ldy #NGLYPH
: stx tmp
  .repeat 2
    ldx tmp
    .repeat 8, i
      lda glyphs+i,x
      sta $2007
    .endrepeat
  .endrepeat
  lda tmp
  clc
  adc #8
  tax
  dey
  bne :-
  lda #$20
  sta $2006
  lda #$00
  sta $2006
  ldx #240
: lda #224
  sta $2007
  sta $2007
  sta $2007
  sta $2007
  dex
  bne :-
  ; canvas at column 9, rows 9..21; tile = column*13 + row
  lda #$29
  sta ptr
  lda #$21
  sta ptr+1
  lda #0
  sta tmp             ; row
@row:
  lda ptr+1
  sta $2006
  lda ptr
  sta $2006
  lda tmp
  ldx #14
: sta $2007
  clc
  adc #13
  dex
  bne :-
  lda ptr
  clc
  adc #32
  sta ptr
  bcc :+
  inc ptr+1
: inc tmp
  lda tmp
  cmp #13
  bne @row
  lda #$22            ; first caption
  sta $2006
  lda #$EA
  sta $2006
  ldx #0
: lda names,x
  sta $2007
  inx
  cpx #11
  bne :-
  lda #>sqlo
  sta p1l+1
  sta p2l+1
  lda #>sqhi
  sta p1h+1
  sta p2h+1
  lda #1
  sta spin
  sta upk
  sta drawk
  lda #2
  sta rate
  lda #$20
  sta ax_
  lda #0
  tax
  jsr MUSIC_INIT
  lda #$40
  sta $4017
: bit $2002
  bpl :-
  lda #$08            ; no NMI; sprites use $1000 so the MMC3 counter clocks
  sta $2000
  lda #0
  sta $2006
  sta $2006
  sta $2005
  sta $2005
: bit $2002           ; line up with the start of a frame
  bpl :-
  lda #195
  sta $C000
  sta $C001
  sta $E001
  lda #$08
  sta $2001
  cli

main:
: lda ready
  bne :-
  lda drawk           ; alternate buffers: 0,1,0,1...
  eor #1
  sta drawk
  jsr input
  jsr clear
  jsr transform
  jsr draw
  lda #1
  sta ready
  jmp main

; ---------------- scanline interrupt: once per video frame ----------------
irq:
  pha
  txa
  pha
  tya
  pha
  sta $E000           ; acknowledge
  sta $E001
  inc frames
  inc since
  lda ready
  beq :+
  lda since
  cmp rate
  bcs newpic
: jmp normal
newpic:
  ; ---- new picture: blank the screen early and copy it to CHR-RAM ----
  lda #0
  sta $2001
  ldx upk
  lda #6
  sta $8000
  lda bank6,x
  sta $8001
  lda #7
  sta $8000
  lda bank7,x
  sta $8001
  cpx #0
  bne :+
  jsr upload0
  jmp :++
: jsr upload1
  nop
  nop
  nop
: mmc 6, 0
  mmc 7, 1
  lda #0
  sta $2006
  sta $2006
  sta ready
  sta since
  lda upk
  eor #1
  sta upk
  ldx #DELAYX         ; pad so rendering always restarts on the same scanline
  ldy #DELAY
: dey
  bne :-
: dex
  beq :++
  ldy #0
: dey
  bne :-
  jmp :--
:
  lda #LATCH_UP
  sta $C000
  sta $C001
  lda #$01            ; start drawing at nametable row 8
  sta $2006
  lda #$00
  sta $2006
  lda #$08
  sta $2001
  lda #0
  sta $2005           ; following full frames start at the top again
  sta $2005
  jmp common
normal:
  lda #LATCH_FULL
  sta $C000
  sta $C001
common:
  lda #1
  sta $4016
  sta npad
  lsr
  sta $4016
: lda $4016
  lsr
  rol npad
  bcc :-
  lda holdpad
  eor #$FF
  and npad
  ora pressed
  sta pressed
  lda npad
  sta holdpad
  jsr MUSIC_PLAY
  lda #$40
  sta $4017
  pla
  tay
  pla
  tax
  pla
nmi:
  rti
bank6: .byte 2,4
bank7: .byte 3,5
.include "delay.inc"

; ---------------- input and rotation (fixed step per picture) ----------------
input:
  lda pressed
  sta tmp
  eor #$FF
  and pressed
  sta pressed
  lda tmp
  and #$80
  beq :++
  inc shape
  lda shape
  cmp #NSHAPES
  bcc :+
  lda #0
  sta shape
:
: lda tmp
  and #$40
  beq :+
  lda spin
  eor #1
  sta spin
: ldy shape
  lda rates,y
  sta rate
  tax
step:
  lda spin
  beq manual
  lda axl
  clc
  adc #$70
  sta axl
  bcc :+
  inc ax_
: lda ayl
  clc
  adc #$B0
  sta ayl
  bcc :+
  inc ay_
: lda azl
  clc
  adc #$40
  sta azl
  bcc manual
  inc az_
manual:
  lda holdpad
  and #$08
  beq :+
  inc ax_
: lda holdpad
  and #$04
  beq :+
  dec ax_
: lda holdpad
  and #$02
  beq :+
  inc ay_
: lda holdpad
  and #$01
  beq :+
  dec ay_
: dex
  bne step
  rts

clear:
  ldy drawk
  ldx #COLH-1
  lda #0
  cpy #0
  bne c1
c0:
  .repeat 14, c
    sta BUF0+c*COLH,x
  .endrepeat
  dex
  bpl c0
  rts
c1:
  .repeat 14, c
    sta BUF1+c*COLH,x
  .endrepeat
  dex
  bpl c1
  rts

; ---------------- rotation matrix ----------------
smul:                 ; signed A * signed X -> prod
  sta m1
  stx m2
  eor m2
  sta msign
  lda m1
  bpl :+
  eor #$FF
  clc
  adc #1
  sta m1
: lda m2
  bpl :+
  eor #$FF
  clc
  adc #1
  sta m2
: jsr umul
  bit msign
  bpl :+
  sec
  lda #0
  sbc prod
  sta prod
  lda #0
  sbc prod+1
  sta prod+1
: rts
umul:                 ; unsigned m1*m2 (sum <= 255) -> prod
  lda m1
  sec
  sbc m2
  bcs :+
  eor #$FF
  adc #1
: tay
  lda m1
  clc
  adc m2
  tax
  sec
  lda sqlo+256,x
  sbc sqlo+256,y
  sta prod
  lda sqhi+256,x
  sbc sqhi+256,y
  sta prod+1
  rts

.macro rotate va, vb, sn, cs
  lda va
  ldx cs
  jsr smul
  lda prod
  sta acc
  lda prod+1
  sta acc+1
  lda vb
  ldx sn
  jsr smul
  lda acc
  sec
  sbc prod
  sta acc
  lda acc+1
  sbc prod+1
  sta acc+1
  lda va
  ldx sn
  jsr smul
  lda vb
  pha
  lda acc
  clc
  adc #64
  sta acc
  lda acc+1
  adc #0
  asl acc
  rol
  sta va
  lda prod
  sta acc
  lda prod+1
  sta acc+1
  pla
  ldx cs
  jsr smul
  lda acc
  clc
  adc prod
  sta acc
  lda acc+1
  adc prod+1
  sta acc+1
  lda acc
  clc
  adc #64
  sta acc
  lda acc+1
  adc #0
  asl acc
  rol
  sta vb
.endmacro

basis:                ; rotate (px,py,pz) and store as matrix column Y
  sty vi
  rotate px, pz, siny, cosy
  rotate py, pz, sinx, cosx
  rotate px, py, sinz, cosz
  ldy vi
  lda px
  eor #$80
  sta mat,y
  lda py
  eor #$80
  sta mat+1,y
  lda pz
  eor #$80
  sta mat+2,y
  rts

.macro trig ang, s, c
  ldx ang
  lda sintab,x
  sta s
  txa
  clc
  adc #64
  tax
  lda sintab,x
  sta c
.endmacro

; A = vertex coordinate; add A * matrix column to the three sums
.macro accum col
  eor #$80
  sta p1l             ; 128 + a
  sta p1h
  eor #$FF
  clc
  adc #1              ; 128 - a
  sta p2l
  sta p2h
  .repeat 3, k
    ldy mat+col+k
    lda (p1l),y
    sec
    sbc (p2l),y
    tax
    lda (p1h),y
    sbc (p2h),y
    tay
    txa
    clc
    adc sumx+k*2
    sta sumx+k*2
    tya
    adc sumx+k*2+1
    sta sumx+k*2+1
  .endrepeat
.endmacro

; screen = center + coord * persp / 128
.macro project sum, center, dest, keep
  .local mag, neg, fin
  lda sum
  clc
  adc #64
  sta sum
  lda sum+1
  adc #0
  asl sum
  rol
  sta msign           ; rotated coordinate
  sta keep
  bpl mag
  eor #$FF
  clc
  adc #1
mag:
  sta m1
  jsr umul
  lda prod
  asl
  lda prod+1
  rol
  bit msign
  bmi neg
  clc
  adc #center
  jmp fin
neg:
  eor #$FF
  sec
  adc #center
fin:
  ldy vi
  sta dest,y
.endmacro

transform:
  trig ax_, sinx, cosx
  trig ay_, siny, cosy
  trig az_, sinz, cosz
  lda #127
  sta px
  lda #0
  sta py
  sta pz
  ldy #0
  jsr basis
  lda #0
  sta px
  sta pz
  lda #127
  sta py
  ldy #3
  jsr basis
  lda #0
  sta px
  sta py
  lda #127
  sta pz
  ldy #6
  jsr basis
  ldy shape
  lda vx_lo,y
  sta vpx
  lda vx_hi,y
  sta vpx+1
  lda vy_lo,y
  sta vpy
  lda vy_hi,y
  sta vpy+1
  lda vz_lo,y
  sta vpz
  lda vz_hi,y
  sta vpz+1
  lda ed_lo,y
  sta edp
  lda ed_hi,y
  sta edp+1
  lda nedges,y
  sta ecount
  lda ncalc,y
  sta nc
  lda #0
  sta vi
vloop:
  lda #0
  sta sumx
  sta sumx+1
  sta sumy
  sta sumy+1
  sta sumz
  sta sumz+1
  ldy vi
  lda (vpx),y
  accum 0
  ldy vi
  lda (vpy),y
  accum 3
  ldy vi
  lda (vpz),y
  accum 6
  lda sumz            ; depth first
  clc
  adc #64
  sta sumz
  lda sumz+1
  adc #0
  asl sumz
  rol
  sta pz
  tay
  lda persp,y
  sta m2
  project sumx, 56, scrx, px
  project sumy, 52, scry, py
  ; the opposite vertex: same numbers negated, at the mirrored depth
  ldy shape
  lda issym,y
  beq nomirror
  lda pz
  eor #$FF
  clc
  adc #1
  tay
  lda persp,y
  sta m2
  lda vi
  clc
  adc nc
  sta tmp
  .repeat 2, k
  .scope
    lda px+k
    eor #$FF
    clc
    adc #1
    sta msign
    bpl mag
    eor #$FF
    clc
    adc #1
  mag:
    sta m1
    jsr umul
    lda prod
    asl
    lda prod+1
    rol
    bit msign
    bpl :+
    eor #$FF
    clc
    adc #1
  : clc
    adc #(56-k*4)
    ldy tmp
    sta scrx+k*$40,y
  .endscope
  .endrepeat
nomirror:
  inc vi
  lda vi
  cmp nc
  beq :+
  jmp vloop
: rts

; ---------------- lines ----------------
draw:
  lda #0
  sta vi
eloop:
  ldy vi
  lda (edp),y
  tax
  iny
  lda (edp),y
  iny
  sty vi
  tay
  lda scrx,x
  sta x0
  lda scry,x
  sta y0
  lda scrx,y
  sta x1
  lda scry,y
  sta y1
  jsr line
  dec ecount
  bne eloop
  rts

line:
  lda x1              ; |dx|, |dy|
  sec
  sbc x0
  bcs :+
  eor #$FF
  adc #1
: sta dx
  lda y1
  sec
  sbc y0
  bcs :+
  eor #$FF
  adc #1
: sta dy
  cmp dx
  bcc xmajor
  beq xmajor
  jmp ymajor

.macro swapends
  lda x0
  ldx x1
  stx x0
  sta x1
  lda y0
  ldx y1
  stx y0
  sta y1
.endmacro

.macro setptr          ; ptr = column of x0 in the draw buffer
  ldx x0
  lda collo,x
  sta ptr
  lda drawk
  asl
  asl
  asl
  ora #>BUF0
  adc colhi,x
  sta ptr+1
.endmacro

.macro nextcol
  .local nc1
  lda ptr
  clc
  adc #COLH
  sta ptr
  bcc nc1
  inc ptr+1
nc1:
.endmacro

xmajor:               ; always left to right
  lda x0
  cmp x1
  bcc :+
  swapends
: setptr
  ldy y0
  lda dx
  lsr
  sta err
  ldx dx
  inx                 ; pixel count
  lda x0
  and #7
  asl
  sta mask            ; jump-table index
  lda y0
  cmp y1
  bcc xd
  beq xd
  jmp xup

.macro xrun label, step
  .local tbl
label:
  stx tmp
  ldx mask
  lda tbl+1,x
  pha
  lda tbl,x
  pha
  ldx tmp
  rts
tbl:
  .repeat 8, k
    .word .ident(.sprintf("%s_%d", .string(label), k))-1
  .endrepeat
  .repeat 8, k
  .ident(.sprintf("%s_%d", .string(label), k)):
    .scope
      lda (ptr),y
      ora #($80>>k)
      sta (ptr),y
      dex
      bne go
      rts
    go:
      lda err
      sec
      sbc dy
      bcs keep
      adc dx
      step
    keep:
      sta err
    .endscope
  .endrepeat
  nextcol
  jmp .ident(.sprintf("%s_0", .string(label)))
.endmacro
xrun xd, iny
xrun xup, dey

ymajor:               ; always top to bottom
  lda y0
  cmp y1
  bcc :+
  swapends
: setptr
  ldy x0
  lda pixmask,y
  sta mask
  ldy y0
  lda dy
  lsr
  sta err
  ldx dy
  inx
  lda x0
  cmp x1
  bcc yr
  beq yr
  jmp yl
yr:
  lda (ptr),y
  ora mask
  sta (ptr),y
  dex
  beq yrdone
  iny
  lda err
  sec
  sbc dx
  bcs :+
  adc dy
  lsr mask
  bne :+
  ror mask            ; carry was set by lsr: back to $80, next column
  sta err
  nextcol
  jmp yr
: sta err
  jmp yr
yrdone:
  rts
yl:
  lda (ptr),y
  ora mask
  sta (ptr),y
  dex
  beq yrdone
  iny
  lda err
  sec
  sbc dx
  bcs :+
  adc dy
  asl mask
  bne :+
  rol mask
  sta err
  lda ptr
  sec
  sbc #COLH
  sta ptr
  bcs yl
  dec ptr+1
  jmp yl
: sta err
  jmp yl

.segment "VECTORS"
  .word nmi, reset, irq
