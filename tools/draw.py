"""Draw the lists from tests/draw.lua as images. python -I tools/draw.py <folder>"""
import glob,re,sys
from PIL import Image,ImageDraw,ImageFont
F="GoblinDash/Fonts/FiraSansCondensed-Medium.ttf"; tex={}; fonts={}
def load(n):
    if n not in tex: tex[n]=Image.open("GoblinDash/Art/"+n).convert("RGBA")
    return tex[n]
def font(s): return fonts.setdefault(s,ImageFont.truetype(F,round(s)))
for f in sorted(glob.glob(sys.argv[1]+"/*.txt")):
    im=Image.new("RGBA",(676,436)); warn=[]
    for l in open(f,encoding="utf-8"):
        p=l.rstrip("\n").split("\t"); x,y,w,h=map(float,p[1:5]); clip=p[5]=="1"; o=Image.new("RGBA",im.size); d=ImageDraw.Draw(o)
        if p[0]=="fill": d.rectangle((round(x),round(y),round(x+w)-1,round(y+h)-1),fill=tuple(round(float(v)*255) for v in p[6:10])) if w>=1 and h>=1 else None
        elif p[0]=="img":
            t=load(p[6]); a,b,c,e=map(float,p[7:11]); m=a>b; a,b=min(a,b),max(a,b)
            s=t.crop((round(a*t.width),round(c*t.height),round(b*t.width),round(e*t.height)))
            if m: s=s.transpose(Image.FLIP_LEFT_RIGHT)
            s=s.resize((max(1,round(w)),max(1,round(h))),Image.NEAREST); s.putalpha(s.getchannel("A").point(lambda v:round(v*float(p[11])))); o.paste(s,(round(x),round(y)))
        else:
            if len(p)<12 or not p[11]: continue
            q=font(float(p[6])); base=tuple(round(float(v)*255) for v in p[8:11])
            parts=[]; col=base
            for z in re.split(r"(\|c[0-9a-fA-F]{8}|\|r)",p[11]):
                if z=="|r": col=base
                elif z.startswith("|c"): col=tuple(int(z[i:i+2],16) for i in(4,6,8))
                elif z: parts.append((z,col))
            W=sum(q.getlength(z) for z,_ in parts); mid=x+w/2
            sx={"LEFT":x,"RIGHT":x+w-W,"CENTER":mid-W/2}[p[7]]
            if sx<4 or sx+W>672: warn.append(p[11])
            for z,k in parts: d.text((sx,y),z,font=q,fill=k); sx+=q.getlength(z)
        if clip:
            k=Image.new("RGBA",im.size); k.paste(o.crop((18,84,658,364)),(18,84)); o=k
        im.alpha_composite(o)
    im.convert("RGB").save(f[:-3]+"png"); print(f[-20:],"OK" if not warn else "TOO WIDE: "+str(warn))
