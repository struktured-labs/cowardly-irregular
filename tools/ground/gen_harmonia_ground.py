"""Paints Harmonia's whole ground from the village's own map rows: grass, paths, cobbles, both ledges, hedge and town wall.

The look is struktured's pick of 2026-12-24, between Storybook and Lush. No image model. Run from the repo root:
    uv run --no-project --with pillow,numpy,scipy python tools/ground/gen_harmonia_ground.py
Then `git add` the PNG, run tools/update_artist_ledger.py, and copy the printed hash into sprite_manifest.json ground_art.
"""
import hashlib,re,sys,numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.spatial import cKDTree
ST_C = {'g': (128, 184, 80), 'h': (112, 168, 72), 'k': (144, 200, 88), 'l': (168, 216, 96), 'L': (216, 240, 128), 'm': (96, 152, 72), 'd': (56, 120, 72), 'q': (40, 96, 72), 'D': (24, 64, 56), 'e': (232, 184, 120), 'c': (216, 168, 104), 'E': (248, 224, 160), 'f': (192, 136, 88), 'a': (152, 104, 72), 'F': (96, 56, 48), 's': (200, 192, 176), 'S': (240, 232, 208), 'w': (216, 192, 152), 't': (152, 144, 136), 'j': (128, 120, 112), 'J': (96, 88, 96), 'M': (80, 144, 72), 'r': (232, 72, 72), 'y': (248, 216, 80), 'o': (248, 248, 232), 'p': (232, 128, 184), 'b': (176, 168, 160)}
ST_WS = {'hi': (240, 232, 200), 'md': (192, 176, 144), 'lo': (152, 136, 120), 'dk': (104, 88, 88), 'jt': (48, 40, 56), 'ws': (216, 168, 120)}
ST_LEAF = {'L': (200, 240, 96), 'l': (120, 200, 72), 'g': (64, 152, 64), 'd': (40, 104, 72), 'D': (16, 56, 56)}
NAME = 'B2'
GD = 0.34
BIG = None
FLP = 0
GT = None
ST = None
SHX = 0
SHY = 0
def SH(a, k): return ((a*k*.82+np.array((24, 40, 56))*.18)//8*8).astype(int)
T=32
src=open('src/maps/villages/HarmoniaVillage.gd').read()
rows=re.findall(r'"([^"]+)"',src[src.index('var map_data'):src.index('# Elevation')]); H,W=len(rows),len(rows[0]); PH,PW=H*T,W*T
C=ST_C
def stamp(out,art,y,x):
    for dy,row in enumerate(art):
        for dx,ch in enumerate(row):
            if ch!='.' and 0<=y+dy<out.shape[0] and 0<=x+dx<out.shape[1]: out[y+dy,x+dx]=C[ch]
TUFT=[['.l..l.l.','dl.dldld','mdldmdlm','.mdmmdm.'],['l...l.','dl.dl.','mdldlm','.mddm.'],['.l.','ldl','mdm'],['..l..l','l.dl.d','dldmdl','.mdddm'],["...l....","l..ll.l.","dl.ld.ld","mdlddldm",".mddddm."],["..L.","l.l.","dldl","mddm"],["..l...","l.l.l.","dldld.",".ddd.."],["l..l","dl.d",".dd."],[".l..l.","dl.ld.",".d.d.."],["l.l","d.d"]]
CLUMP=[["..hh.hh..",".hmhhmhh.","hhhmhhhmh",".hhhhhhh.","..hh.hh.."],[".hh.h.","hmhhhh","hhhmhh",".hhhh."],["..kk...k.",".kkkk.kkk","kklkkkklk",".kkkkkkk.","...kk.k.."],[".kk.k","kklkk",".kkkk"],["hh.h","hhhh",".hh."]]
CLOVER=[[".l.l.","lkdlk",".dkd.","..d.."],["l.l","kdk",".d."],[".o..",".l.l","ldkl",".d.d"]]
BARE=[["ee.","cee"],["e.e",".c."],[".ee.","ecce",".ee."],["c"]]
DOT=[["l"],["d.","d."],["ll"],["d"]]
FLOW=lambda c:[['.'+c+c+'.',c+'y'+c+c,'.'+c+c+'.','..d.','.dd.'],["."+c+".",c+("y" if c!="y" else "f")+c,"."+c+".",".d.","dd."],[c+c,c+c,"d."]]
WS=ST_WS
LEAF=ST_LEAF
def course(out,y0,h,x0,x1,seed,wmin=9,wmax=15,tone=0,cap=False):
    '''one row of cut stones with crisp corners, lit from the top left'''
    rg=np.random.default_rng(seed); x=x0-int(rg.integers(0,8))
    while x<x1:
        w=int(rg.integers(wmin,wmax)); a,b=max(x,x0),min(x+w,x1); warm=rg.random()<.22
        if b-a>1:
            md=WS['ws'] if warm else WS['md']; md=tuple(max(0,c-tone) for c in md)
            out[y0:y0+h,a:b]=WS['jt']; out[y0:y0+h-1,a:b-1 if b==x+w else b]=md
            out[y0,a:b-1]=tuple(max(0,c-tone//2) for c in WS['hi']); out[y0+h-2,a+1:b-1]=WS['lo']; out[y0+1:y0+h-2,max(a,b-2):b-1]=WS['lo']
            if not cap: out[y0,a]=out[y0,b-1 if b-1<x1 else x1-1]=WS['jt']; out[y0+h-2,a]=WS['dk']
            if rg.random()<.3 and w>9: cx=a+int(rg.integers(2,max(3,b-a-4))); out[y0+h//2,cx:cx+2]=WS['lo']
        x+=w
def face(out,cx,cy,k):
    y=cy*T; x0,x1=cx*T,(cx+1)*T
    rg=np.random.default_rng(k)
def structures(out,rng):
    # the ledge at row 9: cut stone, a grass lip above, a shadow below
    for R in (9,22):
        y=R*T; stairs=set(x for x,c in enumerate(rows[R]) if c=='^')
        runs=[]; x=2
        while x<W-2:
            if x in stairs or rows[R][x] in 'HIAPGB': x+=1; continue
            a=x
            while x<W-2 and x not in stairs and rows[R][x] not in 'HIAPGB': x+=1
            runs.append((a*T,x*T))
        for i,(a,b) in enumerate(runs):
            course(out,y+2,9,a,b,R+2+i,tone=0); course(out,y+11,10,a,b,31+i,tone=8); course(out,y+21,10,a,b,51+i,tone=20)
            out[y+31,a:b]=WS['jt']
            g=out[y-6,a:b]; lawn=g[:,1]>g[:,0]+4
            for x in range(a,b):
                if lawn[x-a]:
                    h=int([2,4,3,5,2,3,6,3][(x*5+x//7)%8]); out[y:y+h,x]=C['d']; out[y+h-1,x]=C['D']; out[y,x]=C['l'] if x%3 else C['g']
                else: out[y,x]=WS['jt']; out[y+1,x]=WS['jt']; out[y-3:y,x]=WS['hi']; out[y-1,x]=WS['lo']; 
                if not lawn[x-a] and x%13==0: out[y-3:y,x]=WS['jt']
            # shadow at the foot, three rows, each colour one step darker
            for d in range(5 if True else 0):
                row=out[y+32+d,a:b]; out[y+32+d,a:b]=SH(row,0.72 if d<3 else 0.86)
            rg=np.random.default_rng(68+R+i)
            for _ in range((b-a)//40):   # ivy and moss
                vx=int(rg.integers(a,b-5)); 
                for d in range(int(rg.integers(6,20))):
                    q=vx+[0,1,0,-1][(d//2)%4]; 
                    if a<=q<b-2: out[y+d,q:q+2]=LEAF['g' if d%3 else 'l']; out[y+d,q+2]=LEAF['D']
        for x in sorted(stairs):
            for n in range(4):
                yy=y+n*8; a,b=x*T,(x+1)*T
                out[yy:yy+5,a:b]=(200,192,168); out[yy,a:b]=(232,224,200); out[yy+4,a:b]=WS['md']; out[yy+5:yy+7,a:b]=WS['lo']; out[yy+7,a:b]=WS['jt']
                for q in range(a+(5 if n%2 else 13),b,17): out[yy+1:yy+7,q]=WS['dk']
            if x-1 not in stairs: out[y:y+32,x*T:x*T+4]=WS['md']; out[y:y+32,x*T]=WS['jt']; out[y:y+32,x*T+3]=WS['dk']; out[y:y+32,x*T+1]=WS['hi']
            if x+1 not in stairs: q=(x+1)*T; out[y:y+32,q-4:q]=WS['md']; out[y:y+32,q-1]=WS['jt']; out[y:y+32,q-4]=WS['dk']; out[y:y+32,q-3]=WS['hi']
    # hedge ring (e): one clipped mass, rounded, made of leaf clumps
    h=np.kron(np.array([[c=='e' for c in r] for r in rows]),np.ones((T,T),bool)); yy,xx=np.mgrid[:PH,:PW]
    h=nd.gaussian_filter(h.astype(float),4)>.42; rag=np.array([0,1,2,1,0,1])[((xx//3+yy//3))%6]; di=nd.distance_transform_edt(h); h&=~(di<=rag*.9); di=nd.distance_transform_edt(h)
    out[h]=LEAF['g']; rg=np.random.default_rng(9)
    CL=[[".ll.","lLll","dlgd",".dd."],[".l..","lLl.","ldgd",".dd."],["ll.","Lgl","ddd"],[".gg.","glgd","gdgD",".DD."]]
    # mounds, each lit from the top left: light leaves, middle, dark foot, a dark gap between them
    cy=(yy//16)*16+8+np.where((xx//16)%2,2,-1); cxm=(xx//16)*16+8; dy_=yy-cy; dx_=xx-cxm; rad=np.sqrt(dy_**2+dx_**2); lit=dy_+dx_
    bump=np.array([0,1,0,-1,1,0,-1])[((xx//2)*3+(yy//2)*5)%7]*2
    out[h&(lit+bump<-7)]=LEAF['l']; out[h&(lit+bump>6)]=LEAF['d']; out[h&(rad+bump*.6>10.4)]=LEAF['D']
    for y0 in range(0,PH,4):
        for x0 in range(0,PW,5):
            a_,b_=y0+int(rg.integers(0,3)),x0+int(rg.integers(0,3))
            if a_+3>=PH or b_+3>=PW or not h[a_,b_] or rad[a_,b_]>9 or rg.random()<.35: continue
            q=lit[a_,b_]; pat=([".L.","LlL"] if q<-4 else [".l.","lgl"] if q<4 else [".g.","gdg"])
            for dy,rw in enumerate(pat):
                for dx,ch in enumerate(rw):
                    if ch!='.' and h[a_+dy,b_+dx]: out[a_+dy,b_+dx]=LEAF[ch]
    up=nd.distance_transform_edt(np.pad(h,1)[1:-1,1:-1]); low=h&~np.roll(h,-5,0); right=h&~np.roll(h,-4,1); out[low&(((xx+yy)%3)>0)]=LEAF['d']; out[right&(((xx+yy)%2)>0)]=LEAF['d']
    out[h&(di<=1)]=LEAF['D']
    sh=~h&(np.roll(h,3,0)|np.roll(h,3,1)); out[sh]=SH(out[sh],.74)
    # town wall (W): two rows of capstones seen from above, face showing where it looks south
    for yc in range(H):
        for xc in(0,W-1):
            course(out,yc*T,16,xc*T,(xc+1)*T-2,200+yc*2+xc,13,18); course(out,yc*T+16,16,xc*T,(xc+1)*T-2,201+yc*2+xc,13,18)
        out[yc*T:(yc+1)*T,T-2:T]=WS['jt']; out[yc*T:(yc+1)*T,(W-1)*T]=WS['jt']
    for yr in(0,H-1):
        [(course(out,yr*T,12,p0,p1,300+yr+p0,14,22,cap=True), course(out,yr*T+12,10,p0,p1,310+yr+p0,tone=8), course(out,yr*T+22,10,p0,p1,320+yr+p0,tone=20)) for p0,p1 in (((0,PW),) if yr==0 else ((0,20*T),(24*T,PW)))]
    for xc in (19,24):   # the two wall ends beside the south gate
        y=32*T; course(out,y,12,xc*T,(xc+1)*T,400+xc,14,22,cap=True); course(out,y+12,10,xc*T,(xc+1)*T,410+xc,tone=8); course(out,y+22,10,xc*T,(xc+1)*T,420+xc,tone=20); out[y:y+32,xc*T]=out[y:y+32,(xc+1)*T-1]=WS['jt']
    s2=np.zeros((PH,PW),bool); s2[:,T:T+4]=True; out[s2]=SH(out[s2],.7)
    return out
HARMONIA_WALKS = ((9,7.9,12.4,8.5),(9,13.9,12.4,14.5),(9,20.9,13.4,21.5),(10.5,25.9,14.4,26.5),(33,7.9,31,8.5),(32,13.9,28.4,14.5),(34.5,20.9,31.4,21.5))
HARMONIA_TREES = ((4,5),(39,5),(4,14),(39,14),(3,19),(5,24))


def build(kindname,seed=5):
    ground, rng = paint_ground(rows, kindname, seed, HARMONIA_WALKS, HARMONIA_TREES)
    return structures(ground,rng).astype('uint8')


def paint_ground(rows, kindname, seed, walks, trees):
    """Paint terrain only. Each village supplies its own door paths and tree positions."""
    H,W=len(rows),len(rows[0])
    PH,PW=H*T,W*T
    rng=np.random.default_rng(seed); G1=kindname=="G1"
    kind=np.array([[{'d':1,'p':2,'X':2,'F':2,'^':2}.get(c,0) for c in r] for r in rows]); big=np.kron(kind,np.ones((T,T),int))
    if G1:
        def walk(x0,y0,x1,y1,w):
            for i in range(int(max(abs(x1-x0),abs(y1-y0))*T)+1):
                t=i/(max(abs(x1-x0),abs(y1-y0))*T); cx=int((x0+(x1-x0)*t)*T); cy=int((y0+(y1-y0)*t)*T); a=big[max(0,cy-w):cy+w,max(0,cx-w):cx+w]; a[a==0]=1
    else:
        def walk(x0,y0,x1,y1,w):
            for cx in range(int(min(x0,x1)*2),int(max(x0,x1)*2)+1):
                a=big[int(y1*2)*16:int(y1*2)*16+16,cx*16:cx*16+16]; a[a==0]=1
    for dx,dy,rx,ry in walks:
        if G1: walk(dx,dy,dx,dy+.6,10)
        walk(dx,dy+.6,rx,ry,10)
    n=nd.gaussian_filter(rng.standard_normal((PH,PW)),13); n=n/n.std()*(0.10 if G1 else 0)
    path=nd.gaussian_filter((big>0).astype(float),7)+n>0.5
    # tufts of grass over the path: short teeth, a fixed rhythm for the tiled one
    yy,xx=np.mgrid[:PH,:PW]; dist=nd.distance_transform_edt(path)
    r1=np.kron(rng.integers(0,3,(PH//4+1,PW//4+1)),np.ones((4,4),int))[:PH,:PW] if G1 else np.array([0,2,1,0,2,0,1,2])[((xx+yy)//4)%8]
    path&=~((dist>0)&(dist<=r1)); path=nd.binary_opening(path,iterations=2)
    share=nd.gaussian_filter((big==2).astype(float),6)/(nd.gaussian_filter((big>0).astype(float),6)+1e-6)+n
    # stones
    pts=[]
    if G1:
        for y in range(0,PH+9,9):
            for x in range(0,PW+12,11): pts.append((y+rng.uniform(-2.4,2.4),x+(5 if (y//9)%2 else 0)+rng.uniform(-2.6,2.6)))
    else:
        base=[(4,4,),(4,14),(4,25),(12,9),(12,20),(12,30),(20,3),(20,15),(20,26),(28,10),(28,20),(28,31)]; jit=np.random.default_rng(3).uniform(-1.6,1.6,(2,12,2))
        for ty in range(-1,H+1):
            for tx in range(-1,W+1):
                v=0 if (tx*7+ty*3)%3 else 1; pts+= [(ty*T+a+jit[0][i][0],tx*T+b+jit[0][i][1]) for i,(a,b) in enumerate(base)]
    P=np.array(pts); d,ix=cKDTree(P*(1.18,1)).query(np.c_[yy.ravel()*1.18,xx.ravel()],k=3); id_=ix[:,0].reshape(PH,PW)
    joint=((d[:,1]-d[:,0])<1.5)|((d[:,2]-d[:,0])<3.6); joint=joint.reshape(PH,PW)
    # Points outside the canvas can have no pixels; only measure visible stones.
    visible = np.unique(id_)
    keep = np.zeros(len(P), dtype=bool)
    keep[visible] = nd.mean(share, id_, visible) > 0.5
    cob = path & keep[id_]
    # every stone whole: one cut by the grass is fine, one cut by dirt is not
    out=np.zeros((PH,PW,3),int); out[:]=C['g']
    out[path]=C['e']
    # broad, clumpy second tones: scalloped by a checker step, never a gradient
    fld=nd.gaussian_filter(np.kron(rng.standard_normal((PH//8,PW//8)),np.ones((8,8))),7); fld/=fld.std(); chk=((yy+xx)%2)==0
    if GT is not None: out[~path]=GT[~path]
    dn2=np.roll(fld,(90,40),(0,1)); out[path&(dn2>.7)]=C['c']; out[path&(dn2>.5)&(dn2<=.7)&chk]=C['c']
    hue=(rng.integers(0,7,len(P)) if G1 else (np.arange(len(P))*5%7))[id_]
    body=cob&~joint
    fam=[((216, 208, 184), (192, 184, 160), (168, 160, 144), (136, 128, 120)), ((216, 200, 160), (200, 176, 136), (176, 152, 120), (144, 120, 104)), ((200, 208, 200), (176, 184, 176), (152, 160, 160), (120, 128, 136))]
    pick=np.array([0,1,0,2,0,1,2])[hue]; J=joint
    u1=np.roll(J,1,0)|np.roll(J,1,1); u2=np.roll(J,2,0)&~u1; d1=np.roll(J,-1,0)|np.roll(J,-1,1); d2=(np.roll(J,-2,0)|np.roll(J,-2,1))&~d1
    for i,(hi,md,lo,dk) in enumerate(fam):
        z=body&(pick==i); out[z]=md; out[z&d2]=lo; out[z&d1]=dk; out[z&u1]=hi
    out[cob&J]=C['j']; out[cob&J&(np.roll(body,1,0))]=C['J']       # the joint under a stone is its shadow
    near=nd.distance_transform_edt(path)<=9; moss=cob&J&near&(np.kron(rng.random((PH//6+1,PW//6+1)),np.ones((6,6)))[:PH,:PW]<.34); out[moss]=C['M']
    if ST is not None:
        out[cob]=ST[cob]; J=joint; edge_=cob&(nd.distance_transform_edt(cob)<=1); out[edge_]=C['J']
    # dirt marks
    free=path&~cob; din=nd.distance_transform_edt(free)
    def scatter(mask,step,prob,arts,border):
        dd=nd.distance_transform_edt(mask)
        for y in range(0,PH,step):
            for x in range(0,PW,step):
                if G1: yy_,xx_,go,k=y+rng.integers(0,step),x+rng.integers(0,step),rng.random()<prob,rng.integers(len(arts))
                else:
                    q=(x//step*5+y//step*3+(x//T*7+y//T*11)%4*3); yy_,xx_,go,k=y+(q*3)%max(1,step-5),x+(q*5)%max(1,step-6),(q%10)<prob*10,q%len(arts)
                yy_=min(yy_,PH-6); xx_=min(xx_,PW-7)
                if go and dd[yy_,xx_]>border and dd[min(PH-1,yy_+4),min(PW-1,xx_+5)]>border: stamp(out,arts[k],yy_,xx_)
    scatter(free,12,.5,[["ff"],["E."],["f"],["EE","f."],["fff"],["EEE.","ffa."],["a"]],3); scatter(free,26,.4,[["Sb.","bbt",".FF"],["Sb","tF"]],4)
    lawn=~path
    scatter(lawn,13,.62*GD,CLUMP,5); scatter(lawn,12,.62*GD,TUFT,5); BIG and scatter(lawn,26,.75,BIG,7); scatter(lawn,34,.42,CLOVER,7); scatter(lawn,9,.34,DOT+[['m'],['mm'],['d.d'],['L']],3)
    edge=lawn&(nd.distance_transform_edt(lawn)<15); edge2=lawn&(nd.distance_transform_edt(lawn)>4)&(nd.distance_transform_edt(lawn)<13)
    for y in range(0,PH,11):
        for x in range(0,PW,11):
            yy_=min(PH-4,y+rng.integers(0,11)); xx_=min(PW-5,x+rng.integers(0,11))
            if edge2[yy_,xx_] and edge2[yy_+2,min(PW-1,xx_+3)] and rng.random()<.3: stamp(out,BARE[rng.integers(4)],yy_,xx_)
    fmask=np.kron(np.array([[ch=='f' for ch in r] for r in rows]),np.ones((T,T),bool))&lawn
    for i,c in enumerate("ryop"): 
        m=fmask&(np.kron((np.add.outer(np.arange(H)*3,np.arange(W)*5)%4==i),np.ones((T,T),bool))); scatter(m,11,.62,FLOW(c),2); FLP and scatter(lawn&(np.kron((np.add.outer(np.arange(H)*5,np.arange(W)*3)%4==i),np.ones((T,T),bool))),13,FLP,FLOW(c),5)
    # Lush gathers where nobody walks: along hedge, wall and houses, under the trees
    solid=np.kron(np.array([[ch in 'HIAPGBeW' for ch in r] for r in rows]),np.ones((T,T),bool)); away=nd.distance_transform_edt(~solid)
    for tx,ty in trees: away=np.minimum(away,np.sqrt((xx-(tx+.5)*T)**2+(1.5*(yy-(ty+.85)*T))**2)*.8)
    n2=nd.gaussian_filter(rng.standard_normal((PH,PW)),9); n2/=n2.std(); deep_=lawn&(nd.distance_transform_edt(lawn)>3)
    drift=deep_&(away<17+11*n2); edge_=np.array([0,2,1,3,1,0,2,1])[((xx//2)+(yy//2)*3)%8]
    drift&=nd.distance_transform_edt(drift)>edge_; out[drift]=C['m']; out[drift&(((xx//3)*5+(yy//3)*7)%9<3)]=C['h']; rimd=drift&(nd.distance_transform_edt(drift)<=1.5); out[rimd]=C['h']
    LC=[[".l.l.","lkdlk",".dkd."],[".k.k.","khdhk",".qhq."],["l.l","kdk",".q."],[".g.g","gkqk",".qg."]]
    scatter(drift,5,.9,LC,0); scatter(drift,13,.45,[["LL","L."],["L"]],1)
    n3=nd.gaussian_filter(rng.standard_normal((PH,PW)),14); n3/=n3.std()
    for i_,c_ in enumerate("oypr"): scatter(drift&(np.floor((n3+2)*1.6).astype(int)%4==i_),8,.6,FLOW(c_),1)
    scatter(lawn&~drift&(away<60),30,.3,FLOW("o"),5)
    # crisp edge: dark line on the grass, light blade line inside it, a hard shadow on the path under the lawn
    dl=nd.distance_transform_edt(lawn); out[lawn&(dl<=1)]=C['D']; lip=lawn&(dl>1)&(dl<=2.3); out[lip]=C['q']; out[lip&(((xx*3+yy)%7)<4)]=C['d']; out[lawn&(dl>2.3)&(dl<=3.3)&(((xx+2*yy)%5)<3)]=C['l']
    sh=path&(np.roll(lawn,1,0)|np.roll(lawn,2,0)|np.roll(lawn,1,1)); out[sh&free]=C['f']; out[sh&cob]=C['t']; out[sh&cob&joint]=C['J']
    rim=free&nd.binary_dilation(cob); out[rim]=C['F']; rim2=free&~rim&nd.binary_dilation(cob,iterations=2)&(np.roll(rim,1,0)); out[rim2]=C['a']
    return out, rng

if __name__ == "__main__":
    p = build("G1")
    p = np.asarray(Image.fromarray(p.clip(0,255).astype('uint8')).quantize(72,method=Image.MEDIANCUT,dither=Image.NONE).convert('RGB'))//8*8
    Image.fromarray(p.astype('uint8')).save('assets/sprites/tiles/grounds/harmonia_village.png')
    print('map_sha256', hashlib.sha256("\n".join(rows).encode()).hexdigest(), p.shape)
