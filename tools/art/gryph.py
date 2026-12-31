"""Gryphon: cut out the wings and flap them around the shoulder. The body stays the same in all frames."""
import sys
from PIL import Image,ImageDraw
A=(sys.argv[1] if len(sys.argv)>1 else "raw")+"/"; MG=(255,0,255)
im=Image.open(A+"comfy/in/gryph.png").convert("RGB")
NEAR=[(338,408),(340,392),(362,330),(408,240),(520,155),(620,45),(660,45),(700,60),(718,115),(718,190),(690,250),(640,310),(560,385),(478,440),(400,424),(385,402)]
FAR=[(66,85),(110,66),(170,115),(270,185),(345,250),(376,310),(352,362),(312,352),(262,345),(262,318),(205,315),(150,262),(66,195)]
def part(poly):
    m=Image.new("L",im.size); ImageDraw.Draw(m).polygon(poly,fill=255); p=im.load(); q=m.load()
    for y in range(768):
        for x in range(768):
            r,g,b=p[x,y]
            if q[x,y] and (min(r,b)-g>55 and b>70): q[x,y]=0
    o=Image.new("RGBA",im.size); o.paste(im,(0,0),m); return o,m
near,mn=part(NEAR); far,mf=part(FAR)
body=im.copy(); d=ImageDraw.Draw(body); d.polygon(NEAR,fill=MG); d.polygon(FAR,fill=MG)
d.rectangle((0,0,768,314),fill=MG)
# close head, back and shoulder again
d.polygon([(300,362),(345,366),(400,392),(480,436),(505,446),(505,470),(330,470),(290,420)],fill=(236,186,8))
d.line([(296,352),(345,362),(400,388),(480,434),(506,444)],fill=(10,6,4),width=9)
b0=im.load(); b1=body.load()
for y in range(318,450):      # restore the white neck feathers from the original
    for x in range(120,315):
        r,g,b=b0[x,y]
        if min(r,g,b)>150: b1[x,y]=(r,g,b)
PY=385
def flap(p,k):               # squash vertically around the shoulder line, negative = wing down
    b=p.getbbox(); c=p.crop(b); h=max(1,round(c.height*abs(k))); c=c.resize((c.width,h),Image.NEAREST)
    if k<0: c=c.transpose(Image.FLIP_TOP_BOTTOM)
    o=Image.new("RGBA",(768,900)); o.paste(c,(b[0],PY-round((PY-b[1])*k) if k>0 else PY+round((PY-b[3])*k*-1*-1)),c); return o
for i,k in enumerate((1,.45,-.35,-.65)):
    f=Image.new("RGB",(768,900),MG); w=flap(far,k); f.paste(w,(0,0),w); bm=Image.new("L",(768,768),255); p=body.load(); q=bm.load()
    for y in range(768):
        for x in range(768):
            r,g,b=p[x,y]
            if min(r,b)-g>55 and b>70: q[x,y]=0
    f.paste(body,(0,0),bm); w=flap(near,k); f.paste(w,(0,0),w); f.save(A+f"comfy/out/gy{i}.png")
