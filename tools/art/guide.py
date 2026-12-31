"""Pose guides: a simple mannequin facing right. Angles in degrees from straight down, + = forward."""
import math,sys
from PIL import Image,ImageDraw
P={ # hip height, (thigh, shin) near / far, (upper arm, forearm) near / far
"passA":(0,(4,-2),(62,-38),(-28,30),(25,95)),
"passB":(0,(62,-38),(4,-2),(25,95),(-28,30)),
"downA":(26,(38,-22),(-18,-88),(-45,20),(40,110)),
"contA":(8,(48,30),(-38,-70),(-55,10),(45,110)),
"contB":(8,(-38,-70),(48,30),(45,110),(-55,10)),
"jump":(-60,(75,-25),(45,-60),(130,160),(110,150))}
def limb(d,x,y,a,b,l1,l2,c,w,foot):
    for l,ang in((l1,a),(l2,b)):
        nx,ny=x+l*math.sin(math.radians(ang)),y+l*math.cos(math.radians(ang)); d.line((x,y,nx,ny),fill=c,width=w); d.ellipse((nx-w/2,ny-w/2,nx+w/2,ny+w/2),fill=c); x,y=nx,ny
    if foot: d.line((x-8,y+8,x+44,y+8),fill=c,width=int(w*.8))
for k,(dy,ln,lf,an,af) in P.items():
    im=Image.new("RGB",(768,768),(255,0,255)); d=ImageDraw.Draw(im); hx,hy=370,470+dy
    limb(d,hx,hy,*lf,75,75,(70,70,160),40,1); limb(d,hx+10,hy-110,*af,60,55,(70,70,160),30,0)
    d.rounded_rectangle((hx-62,hy-150,hx+62,hy+18),50,fill=(150,150,150)); d.ellipse((hx-75,hy-330,hx+105,hy-140),fill=(200,200,200)); d.polygon([(hx+95,hy-250),(hx+140,hy-228),(hx+95,hy-210)],fill=(200,200,200))
    limb(d,hx,hy,*ln,75,75,(230,120,40),40,1); limb(d,hx-8,hy-110,*an,60,55,(230,120,40),30,0)
    im.save(f"comfy/in/guide_{k}.png")
