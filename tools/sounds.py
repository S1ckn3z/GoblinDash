"""Generate the short retro sounds from square waves and noise. python -I tools/sounds.py (needs ffmpeg)"""
import math,random,struct,subprocess,wave,os
R=44100; random.seed(7)
def tone(segs,vol=.22,duty=.5):
    out=[]; ph=0
    for f0,f1,d,noise in segs:
        n=int(R*d); hold=0
        for i in range(n):
            k=i/n; f=f0+(f1-f0)*k; ph=(ph+f/R)%1
            if noise:
                if i%max(1,int(R/f))==0: hold=random.uniform(-1,1)
                s=hold
            else: s=1 if ph<duty else -1
            a=min(1,i/90)*min(1,(n-i)/400)
            out.append(s*vol*a*(1-.55*k))
    # gentle low-pass against shrill overtones
    y=0; r=[]
    for s in out: y+=(s-y)*.45; r.append(y)
    return r
S={"jump":[(330,720,.13,0)],"coin":[(988,988,.055,0),(1319,1319,.19,0)],"duck":[(300,190,.08,0)],
"hit":[(260,70,.20,0),(900,180,.28,1)],"record":[(523,523,.09,0),(659,659,.09,0),(784,784,.09,0),(1047,1047,.30,0)],"count":[(520,520,.09,0)],
"power":[(440,440,.06,0),(660,660,.06,0),(880,880,.06,0),(1320,1320,.16,0)],"shield":[(1400,500,.12,0),(3000,700,.22,1)]}
for n,s in S.items():
    d=tone(s,duty=.25 if n in("coin","record","power") else .5); w=wave.open(f"{n}.wav","wb"); w.setparams((1,2,R,0,"NONE","")); w.writeframes(b"".join(struct.pack("<h",int(max(-1,min(1,v))*32767)) for v in d)); w.close()
    subprocess.run(["ffmpeg","-y","-loglevel","error","-i",f"{n}.wav","-map_metadata","-1","-c:a","libvorbis","-q:a","4",f"GoblinDash/Sounds/{n}.ogg"],check=True); os.remove(f"{n}.wav")
