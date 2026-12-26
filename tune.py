import subprocess,re
def go():
    subprocess.run(['python3','build.py'],check=True)
    r=subprocess.run(['python3','timing.py'],capture_output=True,text=True,check=True).stdout.split()
    return (int(r[-1])+int(r[-2]))//2, r[-2:]
TARGET=15052
open('delay.inc','w').write('DELAYX = 1\nDELAY = 1\n'); base,_=go()
# nested loop: each outer pass of DELAYX costs 1281 cycles, each DELAY pass 5
need=TARGET-base; x=need//1281; y=(need-x*1281)//5
open('delay.inc','w').write(f'DELAYX = {x+1}\nDELAY = {y+1}\n'); print(go()[1], x+1, y+1)
