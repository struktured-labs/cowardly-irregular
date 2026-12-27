"""Harmonia's cellar hatch, sword rack and fence, drawn pixel by pixel (no image model)."""
from PIL import Image,ImageDraw
import numpy as np
O='assets/sprites/props/harmonia/'
K=(56,32,40);W=[(216,152,88),(176,112,64),(136,80,48),(96,56,40)]
ST=[(200,192,176),(168,160,144),(136,128,120),(96,88,96)];I=[(144,144,160),(88,88,104),(56,48,64)]
def new(w,h):
    im=Image.new('RGBA',(w,h));return im,ImageDraw.Draw(im)
def R(d,x,y,w,h,c): d.rectangle((x,y,x+w-1,y+h-1),fill=c)
def post(d,x,y,w,h):
    R(d,x,y,w,h,K);R(d,x+1,y+1,w-2,h-2,W[1]);R(d,x+1,y+1,1,h-2,W[0]);R(d,x+w-2,y+1,1,h-2,W[2]);R(d,x+1,y+1,w-2,2,W[0])
    for k in range(6,h-4,7): R(d,x+2,y+k,1,3,W[2])
def rail(d,x,y,w,h,ends=True):
    R(d,x,y,w,h,K);a=x+1 if ends else x;b=w-2 if ends else w
    R(d,a,y+1,b,h-2,W[1]);R(d,a,y+1,b,1,W[0]);R(d,a,y+h-2,b,1,W[2])
# fence: rails run off both sides so neighbours meet
im,d=new(32,23)
for y in (5,13): 
    rail(d,0,y,32,5,False)
    for x in (2,14,29): d.point((x,y+2),fill=W[2])
for x in (3,22):
    post(d,x,0,7,23); d.point((x,0),fill=(0,0,0,0)); d.point((x+6,0),fill=(0,0,0,0))
    for y in (7,15): d.point((x+3,y),fill=I[2])
im.save(O+'fence.png')
# rack: 32x64, same place as today's; the returned sword leans across it
im,d=new(32,64)
R(d,3,57,9,4,K);R(d,4,58,7,2,W[2]);R(d,20,57,9,4,K);R(d,21,58,7,2,W[2])
rail(d,6,17,20,5);rail(d,6,43,20,5)
post(d,5,8,6,51);post(d,21,8,6,51)
# sword, hilt up right, point down left, whole-pixel steps
def bl(t): return 10+t*11/32,52-t
for t in range(33):
    x,y=bl(t);x=int(x);R(d,x-1,int(y),6,1,K)
d.point((10,53),fill=K);d.point((11,53),fill=K)
for t in range(1,33):
    x,y=bl(t);x=int(x);y=int(y);R(d,x,y,2,1,(232,240,248));R(d,x+2,y,1,1,(168,176,200));R(d,x+3,y,1,1,(104,112,144))
for t in (7,11,12,16,20,21): 
    x,y=bl(t);d.point((int(x)+1,int(y)),fill=(96,216,232))
R(d,15,17,16,4,K);R(d,16,18,14,2,(232,184,72));R(d,16,19,14,1,(168,112,48))
R(d,22,9,5,9,K);R(d,23,9,3,8,(136,56,56));
for y in (11,14): R(d,23,y,3,1,(88,40,48))
R(d,21,4,7,6,K);R(d,22,5,5,4,(232,184,72));R(d,23,5,2,1,(248,232,160));R(d,25,8,2,1,(168,112,48))
im.save(O+'sword_rack.png')
# hatch: 68x42, drawn at (-28,-22) from the gate's origin
im,d=new(68,42)
R(d,0,0,56,42,K)
def stones(x,y,w,h,cuts,vert=False):
    c=[0]+cuts+[h if vert else w]
    for i,(a,b) in enumerate(zip(c,c[1:])):
        t=ST[0] if i%3==0 else ST[1];
        box=(x,y+a,w,b-a-1) if vert else (x+a,y,b-a-1,h)
        X,Y,ww,hh=box;R(d,X,Y,ww,hh,ST[1] if i%2 else (184,160,136));R(d,X,Y,ww,1,ST[0]);R(d,X,Y+hh-1,ww,1,ST[2])
R(d,1,1,54,40,ST[3])
stones(1,1,54,5,[11,20,33,43]);stones(1,35,54,6,[8,21,30,44])
stones(1,7,5,28,[9,18],True);stones(50,7,5,28,[7,19],True)
R(d,6,6,44,30,K)
def leaf(x,y,w,h,n):
    R(d,x,y,w,h,K);pw=(w-1)//n
    for i in range(n):
        X=x+1+i*pw;c=W[1] if i%2==0 else (160,96,56);R(d,X,y+1,pw-1,h-2,c);R(d,X,y+1,1,h-2,W[0]);R(d,X+pw-2,y+1,1,h-2,W[2])
        for k in range(8+3*(i%3),h-8,9): R(d,X+2,y+k,1,3,W[2])
    for yy in (y+4,y+h-8):
        R(d,x,yy,w,4,K);R(d,x+1,yy+1,w-2,2,I[1]);R(d,x+1,yy+1,w-2,1,I[0])
        for X in range(x+3,x+w-2,6): d.point((X,yy+2),fill=K)
leaf(6,6,22,30,3)
R(d,24,19,2,5,I[0]);R(d,23,20,1,3,K)
# steps down into the forge light: each has a lit edge
S=[((248,208,104),(248,168,64)),((240,152,64),(208,104,48)),((184,96,48),(144,64,40)),((128,64,48),(96,40,40))]
for i,(hi,lo) in enumerate(S):
    y=7+i*7;R(d,29+0,y,20,6,lo);R(d,29,y,20,2,hi);R(d,29,y+6,20,1,K);R(d,29,y,1+i//2,6,K);R(d,48-i//2,y,1+i//2,6,K)
leaf(56,4,12,34,2)
im.save(O+'cellar_hatch.png')
for n in ('fence','sword_rack','cellar_hatch'):
    a=np.asarray(Image.open(O+n+'.png'));a=a[a[...,3]>0];print(n,Image.open(O+n+'.png').size,len(np.unique(a,axis=0)),'colours',set(a[:,3]),(a[:,:3]%8).max())
