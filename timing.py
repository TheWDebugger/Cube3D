# cycles from IRQ handler entry to the write that turns rendering back on
from py65.devices.mpu6502 import MPU
import re
rom=open('Cube3D.nes','rb').read()[16:]
lab={n:int(a,16) for a,n in re.findall(r'al (\w+) \.(\w+)',open('labels.txt').read())}
def run(k):
    m=[0]*0x10000
    m[0x8000:0xC000]=rom[0x4000*(1+k):0x4000*(2+k)]
    m[0xE000:]=rom[0xE000:0x10000]
    m[lab['ready']]=1; m[lab['since']]=9; m[lab['rate']]=2; m[lab['upk']]=k
    c=MPU(memory=m); c.pc=lab['irq']; c.processorCycles=0
    while c.processorCycles<40000:
        c.step()
        if m[0x2001]==8: return c.processorCycles
    raise SystemExit("never re-enabled")
a,b=run(0),run(1); print('cycles to re-enable',a,b)
