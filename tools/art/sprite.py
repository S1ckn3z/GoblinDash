"""Remove the magenta background, snap to a real pixel grid, share one palette.
sprite.py <output.png> <height> <colours> <source...>  -> height as a number, or s<source pixels per pixel> for a fixed scale. Result: a strip of equal cells with a common scale and ground line."""
import sys, colorsys
from PIL import Image
out,H,N=sys.argv[1],sys.argv[2],int(sys.argv[3]); src=sys.argv[4:]
def key(im):
    im=im.convert("RGB"); w,h=im.size; a=Image.new("L",(w,h),255); p=im.load(); q=a.load()
    # Background: close to the corner colour, plus magenta and its shadow. Purple (more blue than red) and pink are kept
    c=p[3,3]; near=lambda v:max(abs(v[0]-c[0]),abs(v[1]-c[1]),abs(v[2]-c[2]))<48
    pink=lambda v:min(v[0],v[2])-v[1]>55 and v[2]>70 and v[0]>=v[2]-12
    st=[(x,y) for x in range(w) for y in (0,h-1)]+[(x,y) for y in range(h) for x in (0,w-1)]; seen=bytearray(w*h)
    for y in range(h):
        for x in range(w):
            if near(p[x,y]): q[x,y]=0
    while st:
        x,y=st.pop()
        if seen[y*w+x] or not(pink(p[x,y]) or not q[x,y]): continue
        seen[y*w+x]=1; q[x,y]=0
        for nx,ny in((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
            if 0<=nx<w and 0<=ny<h and not seen[ny*w+nx]: st.append((nx,ny))
    R=3; edge=[]
    for y in range(h):
        for x in range(w):
            r,g,b=p[x,y]
            if q[x,y] and min(r,b)-g>18 and r>=b-12 and any(0<=x+i<w and 0<=y+j<h and not q[x+i,y+j] for i,j in((R,0),(-R,0),(0,R),(0,-R))): edge.append((x,y))
    for e in edge: p[e]=(18,12,12)     # pink fringe becomes outline
    # keep only the largest connected area (drops stray pixels and shadows)
    seen=bytearray(w*h); best=[]
    for i in range(0,w*h,3):
        if seen[i] or not q[i%w,i//w]: continue
        st=[i]; seen[i]=1; comp=[]
        while st:
            k=st.pop(); comp.append(k); x,y=k%w,k//w
            for nx,ny in((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
                if 0<=nx<w and 0<=ny<h and not seen[ny*w+nx] and q[nx,ny]: seen[ny*w+nx]=1; st.append(ny*w+nx)
        if len(comp)>len(best): best=comp
    a=Image.new("L",(w,h),0); q=a.load()
    for k in best: q[k%w,k//w]=255
    im.putalpha(a); return im
ims=[key(Image.open(s)) for s in src]
boxes=[i.getchannel("A").getbbox() for i in ims]
# feet of all frames on the same line
low=max(x[3] for x in boxes); fest=H[0]=='S'; H=H.lower()   # S = keep positions
for n,(i,x) in enumerate(zip(ims,boxes)):
    if x[3]!=low and not fest:
        c=Image.new('RGBA',i.size); c.paste(i,(0,low-x[3])); ims[n]=c; boxes[n]=(x[0],x[1]+low-x[3],x[2],low)
# common box: same scale and position in all frames
b=(min(x[0] for x in boxes),min(x[1] for x in boxes),max(x[2] for x in boxes),max(x[3] for x in boxes))
s=float(H[1:]) if H[0]=='s' else (b[3]-b[1])/int(H); H=round((b[3]-b[1])/s); W=round((b[2]-b[0])/s); cells=[]
for im in ims:
    c=Image.new("RGBA",(W,H)); p=im.load(); d=c.load()
    for y in range(H):
        for x in range(W):
            x0,x1=int(b[0]+x*s),max(int(b[0]+x*s)+1,int(b[0]+(x+1)*s)); y0,y1=int(b[1]+y*s),max(int(b[1]+y*s)+1,int(b[1]+(y+1)*s))
            px=[p[i,j] for j in range(y0,min(y1,im.height)) for i in range(x0,min(x1,im.width))]
            op=[v for v in px if v[3]]
            if len(op)*2>=len(px) and op:
                op.sort(key=lambda v:v[0]*3+v[1]*6+v[2]); d[x,y]=op[int(len(op)*.4)][:3]+(255,)   # slightly dark median keeps the outline
    cells.append(c)
strip=Image.new("RGBA",(W*len(cells),H))
for i,c in enumerate(cells): strip.paste(c,(i*W,0))
al=strip.getchannel("A")
# Palette: frequent colours first, rare but clearly different ones (eye white, goggles) are kept
from collections import Counter
cnt=Counter(v[:3] for v in strip.getdata() if v[3])
def dist(u,v): return ((u[0]-v[0])**2*2+(u[1]-v[1])**2*4+(u[2]-v[2])**2*3)
pal=[min(cnt,key=lambda c:sum(c))]
best={c:dist(c,pal[0]) for c in cnt}
while len(pal)<N and best:
    c=max(best,key=lambda c:best[c]*(cnt[c]**.35)); 
    if best[c]<250: break
    pal.append(c)
    for k in best: best[k]=min(best[k],dist(k,c))
for _ in range(6):      # move the centres
    g={}
    for c,n in cnt.items(): g.setdefault(min(range(len(pal)),key=lambda i:dist(pal[i],c)),[]).append((c,n))
    pal=[tuple(round(sum(c[k]*n for c,n in g[i])/sum(n for _,n in g[i])) for k in range(3)) if i in g else pal[i] for i in range(len(pal))]
m={c:min(pal,key=lambda q:dist(q,c)) for c in cnt}
rgb=Image.new("RGB",strip.size); rgb.putdata([m[v[:3]] if v[3] else (0,0,0) for v in strip.getdata()])
z=Image.new("RGBA",rgb.size); z.paste(rgb,(0,0),al); z.save(out); print(out,z.size,"cell",W,H)
