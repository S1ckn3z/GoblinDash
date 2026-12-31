"""Windmill: combine tower and blades, 6 steps of 15 degrees each, slightly faded."""
import sys
from PIL import Image
A=(sys.argv[1] if len(sys.argv)>1 else "raw")+"/"
def cut(n):
    im=Image.open(A+f"comfy/out/{n}_00001_.png").convert("RGBA"); p=im.load()
    for y in range(im.height):
        for x in range(im.width):
            r,g,b,_=p[x,y]
            if min(r,b)-g>18: p[x,y]=(0,0,0,0) if b>70 else (18,12,12,255)
    return im.crop(im.getbbox())
t=cut("mill"); b=cut("blades"); W,H=76,92; S=8; f=Image.new("RGBA",(W*6,H))
t=t.resize((round(t.width*60*S/t.height),60*S),Image.NEAREST); k=68*S; b=b.resize((k,k),Image.NEAREST)
for i in range(6):
    c=Image.new("RGBA",(W*S,H*S)); c.paste(t,((W*S-t.width)//2,(H-60)*S),t); q=b.rotate(-15*i,Image.NEAREST); c.alpha_composite(q,((W*S-k)//2,(H-60+22)*S-k//2+0)) if (H-60+22)*S-k//2>=0 else None
    o=Image.new("RGBA",(W,H)); cp=c.load(); op=o.load()
    for y in range(H):
        for x in range(W):
            v=[cp[x*S+m,y*S+n] for m in range(1,S,2) for n in range(1,S,2)]; a=[z for z in v if z[3]>128]
            if len(a)*2>=len(v): a.sort(key=sum); z=a[len(a)//2]; op[x,y]=tuple(round(u*.66+h*.34) for u,h in zip(z,(196,226,232)))+(255,)
    f.paste(o,(i*W,0))
al=f.getchannel("A"); z=Image.new("RGBA",f.size); z.paste(f.convert("RGB").quantize(24,dither=Image.Dither.NONE).convert("RGB"),(0,0),al); z.save(A+"art/mill.png")
m=Image.open(A+"art/mid.png"); m.paste((0,0,0,0),(0,0,130,14)); m.save(A+"art/mid.png")   # remove the old mill from the layer
