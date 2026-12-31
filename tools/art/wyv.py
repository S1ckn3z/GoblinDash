"""Wyvern: cut out the wing and flap it around the back (same method as gryph.py)."""
import sys
from PIL import Image,ImageDraw
A=(sys.argv[1] if len(sys.argv)>1 else "raw")+"/"; MG=(255,0,255)
im=Image.open(A+"comfy/out/wyv_00001_.png").convert("RGB")
WING=[(296,150),(330,160),(480,90),(700,100),(700,160),(600,300),(515,372),(455,384),(322,384),(318,350),(296,240)]
def bg(c): r,g,b=c; return min(r,b)-g>55 and b>70
m=Image.new("L",im.size); ImageDraw.Draw(m).polygon(WING,fill=255); p=im.load(); q=m.load()
for y in range(768):
    for x in range(768):
        if q[x,y] and bg(p[x,y]): q[x,y]=0
wing=Image.new("RGBA",im.size); wing.paste(im,(0,0),m)
body=im.copy(); d=ImageDraw.Draw(body); d.polygon(WING,fill=MG); d.rectangle((308,0,768,376),fill=MG)
d.rectangle((622,376,690,400),fill=MG); body.paste(im.crop((610,380,690,420)),(610,380))
d.line([(296,356),(322,372),(340,384),(455,388)],fill=(10,6,4),width=9)
d.polygon([(290,364),(318,378),(340,390),(330,400),(284,400)],fill=(166,106,36))
PY=385
for i,k in enumerate((1,.45,-.35,-.65)):
    b=wing.getbbox(); c=wing.crop(b); h=max(1,round(c.height*abs(k))); c=c.resize((c.width,h),Image.NEAREST)
    if k<0: c=c.transpose(Image.FLIP_TOP_BOTTOM)
    f=Image.new("RGB",(768,900),MG); f.paste(body,(0,0)); f.paste(c,(b[0],PY-h if k>0 else PY+4),c); f.save(A+f"comfy/out/wy{i}.png")
