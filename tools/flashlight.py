"""Model the first-person hand and flashlight. Dimensions are millimetres.
Run with the same Python environment as make_rig.py. No DCC add-ons needed.
"""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.interpolate import CubicSpline
from make_rig import GLB

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/player'
OUT.mkdir(exist_ok=True,parents=True)
STEEL, GOLD, RUBBER, HIDE, CANVAS, SKIN, NAIL, CORD, GLASS, PAD, ZIPPER=range(11)
PAL=np.array([
    [57,55,53], [120,76,44], [31,29,25], [47,41,38], [79,69,55], [141,92,76],
    [163,115,98], [146,120,88], [199,204,182], [39,35,34], [99,78,56]
],float)/255
TYPE=[0,0,1,2,3,4,5,6,7,2,2]
V=[];N=[];C=[];ST=[];UV=[];F=[]
offset=0
rng=np.random.default_rng(128)


def norm(p):
    p=np.asarray(p,dtype=float)
    return p/np.maximum(np.linalg.norm(p,axis=-1,keepdims=True),1.e-10)


def strip(grid,mat,wear=.0,color=1.,tex=81.,st=None):
    global offset
    rows,cols=grid.shape[:2]
    grid=np.array(grid,dtype=float)
    du=np.roll(grid,-1,axis=1)-np.roll(grid,1,axis=1)
    du[:,0]=du[:,-1]=grid[:,1]-grid[:,-2]
    dv=np.gradient(grid,axis=0)
    normal=norm(np.cross(du,dv))
    ids=np.arange(rows*cols).reshape(rows,cols)
    p=ids[:-1,:-1].ravel()+offset
    q=p+1
    r=p+cols
    s=r+1
    F.extend([np.stack((p,q,r),1),np.stack((r,q,s),1)])
    offset+=grid.size//3
    if st is None:
        steps=np.linalg.norm(np.diff(grid,axis=0),axis=-1).mean(1)
        arc=np.r_[0.,np.cumsum(steps)]/tex
        reach=np.median(np.linalg.norm(np.diff(grid,axis=1),axis=-1).sum(1))/tex
        st=np.dstack(np.meshgrid(np.linspace(0,reach,cols),arc))
    shade=(PAL[mat]**2.2)*np.ones_like(grid)*np.asarray(color)[...,None]
    attr=np.ones((rows,cols,2))
    attr[...,0]=TYPE[mat]/8
    attr[...,1]=wear
    for target,data,m in [(V,grid/1000,3),(N,normal,3),(ST,attr,2),(UV,st,2),(C,shade,3)]:
        target.append(data.reshape(-1,m))


def lathe(profile,mat=STEEL,n=88,teeth=0,ripple=0.):
    # z, radius and exposed-edge wear.
    z,r,w=np.asarray(profile,float).T
    t=np.linspace(0,2*np.pi,n+1)
    height=np.broadcast_to(z[:,None],(len(z),len(t)))
    rad=r[:,None]+ripple*(.5+.5*np.cos(t*teeth))
    strip(np.dstack((rad*np.cos(t),rad*np.sin(t),height)),mat,w[:,None],tex=70.)


def tube(path,rad,mat,n=14,u0=(1.,0.,0.),ry=None,wear=.0,color=1.,tex=81.,distort=None,reverse=False):
    p=np.asarray(path,float)
    axis=norm(np.gradient(p,axis=0))
    u=np.array(u0)
    if abs(u@axis[0])>.91:u=np.eye(3)[np.argmin(np.abs(axis[0]))]
    un=[]
    for a in axis:
        u=norm(u-a*(u@a))
        un.append(u)
    u=np.array(un)
    v=np.cross(axis,u)
    t=np.linspace(0,np.pi*2,n+1)
    if reverse:t=t[::-1]
    dx=np.cos(t)[None,:]*np.broadcast_to(rad,len(p))[:,None]
    dy=np.sin(t)[None,:]*np.broadcast_to(rad if ry is None else ry,len(p))[:,None]
    if distort is not None:
        grow=distort(np.arange(len(p))[:,None],t[None,:])
        dx*=grow
        dy*=grow
    grid=p[:,None]+u[:,None]*dx[...,None]+v[:,None]*dy[...,None]
    strip(grid,mat,wear,color,tex=tex)
    return grid


def section(path,r,aspect=1.,steps=3):
    p=np.asarray(path,float)
    m=np.linspace(0,len(path)-1,(len(path)-1)*steps+1)
    sp=CubicSpline(np.arange(len(path)),p,bc_type='natural')(m)
    rr=CubicSpline(np.arange(len(r)),r,bc_type='natural')(m)
    return sp,rr,rr*aspect


def stitch(path,cord=.31,spacing=2.91,mat=CORD):
    p=np.array(path)
    border=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]
    run=CubicSpline(border,p,bc_type='natural')
    for s in np.arange(.1,border[-1]-spacing,spacing):
        tube(run(s+np.array([.0,.22,.47,.77,.84])*spacing),[.03,cord,cord*1.1,cord,.016],mat,5)


def flashlight():
    # Blackened reflector, steel bezels, turned cuts and knurled collar.
    lathe([(1,30.,.2),(0.,32.,.86),(0.,36.,.78),(.8,37.4,.85),(1.6,37.9,.45),
           (7.4,37.9,.22),(8.2,37.8,.65),(9.1,37.4,.47),(9.3,36.1,.24),(9.7,36.,.11),
           (24.,36.,.08),(25.,35.8,.33),(36.,30.6,.41),(38.,29.9,.46),(40.,29.1,.52),
           (42.,26.,.18),(43.,25.,.15),(50.,25.,.31),(53.,24.6,.54),(54.,23.4,.23),
           (64.,22.9,.07),(161.,22.9,.1),(166.,22.3,.51),(169.,20.2,.09),(169.,.1,.02)])
    lathe([(1.2,.1,.0),(1.2,29.,.0),(1.,31.,.1)],GLASS)
    lathe([(9.5,35.,.02),(10.,36.68,.37),(11.,36.77,.25),(11.3,36.24,.15)],RUBBER)
    lathe([(12.,36.,.09),(12.3,36.44,.21),(21.9,36.44,.11),(22.4,36.,.17)],STEEL,240,80,.237)
    lathe([(24,36.,.18),(24.8,36.46,.44),(29.,36.46,.26),(30.,36.3,.72),
           (30.4,35.9,.55),(30.75,33.2,.21)])
    lathe([(32.,32.,.51),(32.4,33.6,.53),(33.5,33.6,.23),(34.,32.,.4)],RUBBER)
    lathe([(36.,30.3,.49),(36.6,31.9,.53),(38.,31.9,.32),(38.4,30.5,.51)])
    lathe([(40.,27.72,.59),(41.,28.28,.6),(52.,28.28,.19),(53.,27.8,.5),(53.2,24.3,.08)],GOLD)
    for i in [42.4,44.,49.7]:
        lathe([(i,28.,.62),(i+.12,28.46,.11),(i+.52,28.46,.41),(i+.69,28.,.85)],GOLD)
    lathe([(53.1,23.,.3),(53.3,27.8,.8),(53.8,28.1,.64),(56.,28.1,.37),(56.7,27.4,.72),(57.,23.,.15)])
    lathe([(57.,22.6,.2),(57.2,25.,.51),(61.,25.,.3),(61.7,24.,.29),(62.,22.,.21)],RUBBER)
    for a,b in [(63.,65.2),(71.,72.3),(87.,90.),(148.,152.),(156.,163.)]:
        lathe([(a,22.4,.6),(a+.32,23.55,.55),(b-.38,23.55,.16),(b,22.4,.31)])
    lathe([(91.,22.5,.56),(93.,23.45,.12),(147.,23.45,.26),(148.,22.5,.52)],RUBBER,148,74,.45)
    # Thumb-operated switch, set into the tube at eleven o'clock.
    direction=np.array([-.455,.89,0.])
    base=np.array([.0,.0,79.8])
    tube(base+direction*np.array([20.,23.6,24.,24.7,25.,25.7])[:,None],[9.,9.2,9.,8.6,6.45,.02],STEEL,40,wear=.62)
    tube(base+direction*np.array([24.56,26.,26.5,26.8])[:,None],[6.58,6.33,5.61,.05],RUBBER,29)
    for i in range(10):
        a=i*np.pi/5
        direction=np.array([np.cos(a),np.sin(a),0.])
        cap=np.array([.0,.0,4.7])+direction*np.array([37.46,38.,38.23,38.24])[:,None]
        tube(cap,[1.34,1.3,1.23,.1],GOLD,12,wear=.63)


def sewn_margin(corners,radius=.82):
    # A rolled edge and the short separate saddle stitches next to it.
    tube(corners,radius,ZIPPER,n=7)
    stitch(corners+np.array([-.31,.36,.15]),.31,2.77)


def fingertip(path,width,cut,tip_size,angle=.0,n=28):
    p,r,ry=section(path,width,.95,steps=4)
    t=np.linspace(0,1,len(p))
    def wrinkle(i,a):
        return 1.+(.016*np.sin(a*7.+i*.31)+.009*np.cos(i*1.52-2.*a)+.004*np.cos(11.*a+i*1.3))
    # An underlayer of skin continues beneath the split leather edges.
    tone=(.89+.084*np.cos(3.43*t)+.028*np.sin(17.*t))[:,None]
    surface=tube(p,r,SKIN,n,ry=ry,u0=(0,0,1),distort=wrinkle,color=tone,tex=24.)
    gl=int(4*cut)
    width=r[:gl+1]+1.8
    width[-1]+=.42
    base=tube(p[:gl+1],width,HIDE,n,u0=(0,0,1),ry=width*1.019,distort=wrinkle,tex=58.)
    radius=width[-1]
    cuff=tube(p[gl-1:gl+2],[radius-.04,radius+.51,radius-.34],PAD,n,u0=(0,0,1),wear=.44,tex=44.)
    sewn_margin(cuff[0])
    # Small nail plates follow the dorsal side of the final phalanx.
    direction=norm(p[-2]-p[-6])
    radial=p[-5]*np.array([1.,1.,.0])
    outward=norm(radial-direction*(direction@radial))
    left=norm(np.cross(direction,outward))
    start=p[-6]+outward*(r[-6]-1.51)
    nails=start+np.array([-4.4,-3.8,-2.71,-.67,1.,2.,2.8])[:,None]*direction
    nails-=np.array([.9,.6,.03,.0,.14,.67,1.6])[:,None]*outward
    tube(nails,np.array([.21,3.51,4.52,4.59,4.18,3.,.18])*tip_size,NAIL,14,u0=left,
         ry=np.array([.053,.56,.91,1.27,1.03,.81,.044])*tip_size,tex=22.)


def hand():
    def wrinkles(i,a):
        return 1.+.024*np.sin(a*7.+i*.41)+.016*np.cos(4*a+i*.93)+.008*np.sin(11*a+i*.26)
    # Back of the hand. A thickened pad covers the tendons near the wrist.
    sp,rx,ry=section([(35,1,77),(39,0,84),(41,-1,96),(42,-2,124),
                      (42,-5,144),(41,-6,161),(42,-9,187),(41,-12,193)],
                     [2.,10.4,18.3,21.6,22.,24.6,20.,.21],steps=5)
    y=CubicSpline(np.arange(8),[2.,17.,28.4,34.,36.4,35.9,27.,1.3])(np.linspace(0,7,len(rx)))
    palm=tube(sp,rx,HIDE,48,ry=y,distort=wrinkles,tex=69.)
    seam=palm[3:-3,11]+[.0,.51,.0]
    sewn_margin(seam)
    seam=palm[5:-2,22]+[-.28,.0,.0]
    sewn_margin(seam)
    for k in range(4):
        # Four articulated leather knuckle guards, offset along the cylinder.
        z=94.+k*18.78
        h=31.-abs(k-1)*1.61
        row=np.array([[48.,-9.,z],[53.,-7.,z],[60.,-3.,z],[61.,8.,z],[56.,17.,z],[50.,22.,z],[45.,23.,z]])
        tube(row,[1.,6.,8.18,8.2,7.3,5.,.3],PAD,14,u0=(0,0,1),ry=[.5,2.,3.,3.34,2.,1.3,.2],wear=.14)
        # Index, middle, ring and little fingers curl under the barrel.
        size=[1.,1.04,.98,.89][k]
        reach=[0.,.21,1.8,6.1][k]
        path=[(45.,6,z+3.1),(43,-9,z+1.6),(34.,-22.,z+.2),(21.,-30.,z),
              (3.,-34.4,z-.8),(-12.,-32.,z-2.1),(-25.5,-22.3,z-3.4),
              (-32.,-11.-reach,z-4.1),(-33.8,-4.1-reach,z-3.8),
              (-33.5,.1-reach,z-3.8),(-32.8,1.83-reach,z-3.8)]
        fingertip(path,np.array([5.,10.8,11.,10.1,10.43,9.43,9.72,9.2,8.6,5.89,.36])*size,7.46,size*.89,.24)
    # Thumb from the thenar eminence over the top of the power switch.
    thumb=[(41.,6.,173.),(32.,17.,162.),(21.,27.,150.),(12.,32.,146.),
           (0.,33.1,136.),(-11.,31.,126.),(-18.9,27.,119.),(-23.,22.,113.),
           (-26.,18.,110.),(-27.7,14.4,109.),(-28.45,12.,108.)]
    fingertip(thumb,[5.,18.,17.,14.,12.45,12.,11.37,10.7,8.4,5.54,.41],6.65,1.12,-.19)
    path=section([(-8.,43.1,127.),(-4.,46.1,133.),(9.,47.8,144.),(14.,47.6,151.),(22.,39.5,156.),(30.,32.,165.)],[1.]*6)[0]
    sewn_margin(path,.86)


def sleeve():
    def bunch(i,a):
        return 1.+.072*np.sin(.537*i+1.81*np.sin(3.*a-.173*i))+.051*np.cos(.76*i-.83*np.cos(a*7.))+.03*np.sin(a*13.+i*.51)
    z=np.arange(172.,291.,2.)
    r=np.linspace(42.,61.,len(z))
    p=np.stack((40.+(z-172.)*.22,-6.-(z-172.)*.28,z),axis=-1)
    tube(p,r,CANVAS,58,ry=r*1.12,distort=bunch,wear=.45)
    # Cuff, reinforced binding and inset buckle.
    row=np.array([[39,-6,156],[39,-6,158],[39,-6,160],[39,-6,164],[40,-6,175],
                  [40,-6,177],[40,-6,179],[40,-6,181],[40,-6,182]])
    cuff=tube(row,[28.,35.,38.,39.,40.,42.,42.,38.,32.],CANVAS,72,ry=[34.,39.,42.,43.,45.,46.,46.,40.,33.],wear=.31)
    for i in [2,6]:
        sewn_margin(cuff[i],1.22)
    strip1=tube(row[2:7],[39.,40.,41.,42.,42.1],ZIPPER,72,ry=[43.,45.,47.,47.4,47.3],wear=.24)
    stitch(strip1[1],.54,4.)
    stitch(strip1[3],.48,4.)
    for q in [[16.,30.,170.],[7.,22.,170.]]:
        out=norm(np.array([q[0]-40,q[1]+6,0.]))
        tube(q+out*np.array([-1.3,.2,1.24,2.01,2.58])[:,None],[4.4,4.4,4.1,3.3,.1],GOLD,16,wear=.61)


def model():
    flashlight()
    for v in V:
        v[:,2]-=np.clip((v[:,2]-.126)/.034,0.,1.)*.029
    start=len(V)
    hand()
    cuff=len(V)
    sleeve()
    # The right palm comes over the top of the barrel. The wrist crosses
    # behind the cap, and the thumb hooks around on the near side.
    from scipy.spatial.transform import Rotation
    rotation=Rotation.from_euler('z',-.356).as_matrix()@np.diag([1.,-1.,1.])
    for i in range(start,len(V)):
        v=V[i]
        t=np.clip((v[:,2]-.137)/.054,0.,1.)
        s=np.clip((v[:,2]-.16)/.043,0.,1.)
        v[:,:]=v@rotation.T
        v[:,0]-=.013*t+.017*s
        v[:,1]-=.002*t
        v[:,2]+=np.minimum(.002,t*.002)
        if i>=cuff:
            v[:,0]=v[:,0]*.96-.005
            v[:,1]=v[:,1]*.96-.004
            v[:,2]+=.004
        N[i][:,:]=N[i]@rotation.T
        for f in [F[i*2],F[i*2+1]]:
            f[:]=f[:,::-1]
    g=GLB()
    g.g['materials']=[dict(name='Bakelite',pbrMetallicRoughness=dict(roughnessFactor=.56,metallicFactor=.27),doubleSided=True)]
    print('Hand and light',sum(map(len,V)),'vertices',sum(map(len,F)),'triangles')
    for index,(a,b,label) in enumerate([(0,start,'Barrel'),(start,len(V),'Glove')]):
        v,n,st,uv,c=[np.vstack(x[a:b]) for x in [V,N,ST,UV,C]]
        f=np.vstack(F[2*a:2*b])-sum(map(len,V[:a]))
        assert np.isfinite(v).all() and np.isfinite(n).all() and f.min()>=0 and f.max()<len(v)
        args=dict(POSITION=g.accessor(v,ispos=True),NORMAL=g.accessor(n),TEXCOORD_0=g.accessor(uv),
                  TEXCOORD_1=g.accessor(st),COLOR_0=g.accessor(c))
        g.g['meshes'].append(dict(name=label,primitives=[dict(attributes=args,indices=g.accessor(f.ravel(),'I'),material=0,mode=4)]))
        g.g['nodes'].append(dict(name=label,mesh=index))
    g.g['scenes']=[dict(name='Flashlight',nodes=[0,1])]
    for k in ('skins','images','textures'):
        g.g.pop(k)
    g.save(OUT/'Flashlight.glb')



if __name__=='__main__':model()
