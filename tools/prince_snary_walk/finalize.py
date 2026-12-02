import sys, numpy as np
from PIL import Image
from scipy.ndimage import label
CELL=48; FOOT=46
OUTLINE=(20,15,20)
SEL=0.36
cv=np.load(sys.argv[1]); out=sys.argv[2]

def opa(f): return f[...,3]>=128
def shift(f,dx,dy=0):
    g=np.zeros_like(f); h,w=f.shape[:2]
    xs0,xs1=max(0,dx),min(w,w+dx); 
    g[:, xs0:xs1]=f[:, xs0-dx:xs1-dx]; return g
def head_cx(f):
    m=opa(f); ys=np.where(m.any(1))[0]; y0,y1=ys.min(),ys.max()
    top=m[y0:y0+max(4,int((y1-y0)*0.42))]
    return np.where(top)[1].mean()
import colorsys
def protected(rgb):
    h,sat,v=colorsys.rgb_to_hsv(*(np.array(rgb)/255.0))
    return sat>0.45 or v>0.55
def speckle(f):
    """pixels with no same-colour 4-neighbour (and not a deliberate accent) take their neighbours' majority colour; edge pixels become the outline."""
    for _ in range(3):
        m=opa(f); h,w=m.shape; g=f.copy(); changed=0
        for y in range(1,h-1):
            for x in range(1,w-1):
                if not m[y,x]: continue
                col=tuple(f[y,x,:3])
                if col==OUTLINE or protected(col): continue
                nb=[tuple(f[y+dy,x+dx,:3]) for dy,dx in((1,0),(-1,0),(0,1),(0,-1)) if m[y+dy,x+dx]]
                if len(nb)<4 or col in nb: continue
                from collections import Counter
                g[y,x,:3]=Counter(nb).most_common(1)[0][0]; changed+=1
        f=g
        if not changed: break
    m=opa(f); p=np.pad(m,1); edge=m&~(p[:-2,1:-1]&p[2:,1:-1]&p[1:-1,:-2]&p[1:-1,2:])
    # Selective outline (the party's are dark tints of the fill, not black): each silhouette edge pixel becomes a dark shade
    # of the fill just inside it; the near-black head and the interior lines stay black.
    g=f.copy(); h,w=m.shape
    for y,x in zip(*np.where(edge)):
        fills=[f[y+dy,x+dx,:3] for dy,dx in((1,0),(-1,0),(0,1),(0,-1)) if 0<=y+dy<h and 0<=x+dx<w and m[y+dy,x+dx] and not edge[y+dy,x+dx]]
        if not fills: g[y,x,:3]=OUTLINE; continue
        from collections import Counter as _C
        fill=np.array(_C(map(tuple,fills)).most_common(1)[0][0])
        g[y,x,:3]=(np.maximum(fill*SEL,np.array((16,12,16)))//6*6+3).astype(np.uint8)
    f=g
    return f
def clean(f):
    f=speckle(f)
    m=opa(f); lab,n=label(m)   # 4-conn
    if n>1:
        sizes=np.bincount(lab.ravel()); sizes[0]=0
        for i in range(1,n+1):
            if sizes[i]<4: f[lab==i]=0
    return f
# 1) clean + register heads per row (no jitter), 2) centre row
for r in range(4):
    for c in range(4): cv[r,c]=clean(cv[r,c])
    cx=[head_cx(cv[r,c]) for c in range(4)]
    t=int(round(np.median(cx)))
    for c in range(4):
        dx=int(round(t-cx[c])); cv[r,c]=shift(cv[r,c],dx)
    # centre row by median bbox centre
    cen=[]
    for c in range(4):
        xs=np.where(opa(cv[r,c]).any(0))[0]; cen.append((xs.min()+xs.max())/2)
    d=int(round(23.5-np.median(cen)))
    for c in range(4): cv[r,c]=shift(cv[r,c],d)
# 3) idle frames identical: col2 := col0
for r in range(4): cv[r,2]=cv[r,0].copy()
# 4) east := mirror of west
for c in range(4): cv[2,c]=cv[1,c][:, ::-1].copy()
sheet=np.zeros((192,192,4),np.uint8)
for r in range(4):
    for c in range(4): sheet[r*48:(r+1)*48,c*48:(c+1)*48]=cv[r,c]
Image.fromarray(sheet,'RGBA').save(out)
cols=set(map(tuple,sheet[sheet[...,3]>0][:,:3])); print('colours',len(cols))
