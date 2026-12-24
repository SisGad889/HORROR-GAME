"""Hand-patterned leather, stitched joints and the exposed finger pads.
All radii, paths and spacing are in mm in the armature's rest space.
"""
import numpy as np
from scipy.interpolate import CubicSpline, RectBivariateSpline
from scipy.ndimage import map_coordinates
import flashlight as g

rng=np.random.default_rng(4307)
tau=2.*np.pi


def patch(points,kind,wear=0.,color=1.,tex=60.,out=None):
    """Emit an open sheet with one-sided differences at its four free edges."""
    g.strip(points,kind,wear,color,tex)
    normal=g.norm(np.cross(np.gradient(points,axis=1),np.gradient(points,axis=0)))
    if out is not None:
        normal*=np.where(np.sum(normal*out,axis=-1,keepdims=True)<0,-1.,1.)
    g.N[-1][:]=normal.reshape(-1,3)
    return points


def thread(points,r=.248,spacing=2.97,kind=g.CORD,shade=.806):
    p=np.asarray(points)
    steps=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=-1))]
    run=CubicSpline(steps,p,axis=0,bc_type='natural')
    for s in np.arange(.08,steps[-1]-spacing*.8,spacing):
        a,b,c=rng.uniform(-.041,.041,3)
        coords=run(s+np.array([.0,.151+a,.663+b,.812+c])*spacing)
        g.tube(coords,[.091,r,r*1.07,.062],kind,5,color=shade*rng.uniform(.72,1.08),wear=.187)


def welt(points,width=.58,spacing=3.54):
    p=np.asarray(points)
    g.tube(p,width,g.HIDE,7,wear=.581,color=1.37)
    thread(p,width*1.27,spacing,g.CORD,.68)


def hole(point,normal,r=1.):
    # A shallow cup over a pilot hole, rolled-out lip and dark leather backing.
    path=point+normal*np.array([-.57,.13,.224,.197,.133,.071,.061])[:,None]
    g.tube(path,r*np.array([1.37,1.41,1.29,1.13,1.02,.92,.024]),g.HIDE,12,
           color=np.array([.62,2.1,3.98,2.62,.24,.051,.035])[:,None],wear=.14,tex=53.)


def armour(palm,side=1,across=False,arc0=.222,arc1=.775,tag=True):
    """Four molded channels pressed over the metacarpals.
    Sample the underlying glove, keeping clearance around the thumb saddle.
    """
    sides=palm.shape[1]-1
    n=palm.shape[0]
    axis=palm[:,:-1].mean(axis=1)
    ns=g.norm(palm-axis[:,None,:])
    # Work in the neighbourhood of the outside seam, rolled to column 0.
    seg=np.arange(-sides//2,sides//2+1)
    mid=0 if side==1 else sides//2
    def interp(arr):
        grid=arr[:,(seg+mid)%sides]
        return [RectBivariateSpline(np.arange(n),seg,d) for d in grid.transpose(2,0,1)]
    f=interp(palm)
    normals=interp(ns)

    def transfer(s,t):
        s,t=np.broadcast_arrays(s,t)
        if across:
            a=(arc0+(.5+.5*s)*(arc1-arc0))*(n-1)
            b=(t-.522+.017*s)*.359*sides
        else:
            a=(arc0+(t-.071*s)*(arc1-arc0))*(n-1)
            b=(.17-.022*t)*s*sides*side+(.021-.016*t)*sides
        a=np.clip(a,.1,n-1.11)
        p=np.stack([fn.ev(a,b) for fn in f],axis=-1)
        normal=g.norm(np.stack([fn.ev(a,b) for fn in normals],axis=-1))
        return p,normal

    def surface(s,t,d=0.):
        p,v=transfer(s,t)
        sz=np.clip((1.-s**2)*4.,0.,1.)*np.clip((1.-(t*2.-1.)**2)*3.,0.,1.)
        return p+v*np.asarray(d+1.26+sz*.77)[...,None]

    def rounded(s,t):
        s,t=np.broadcast_arrays(s,t)
        return s*(1.-.134*(t*2.-1.)**6),.5+(t-.5)*(1.-.17*s**8)
    def contour(s,t,d=.0):
        s,t=rounded(s,t)
        return surface(s,t,d)

    u,v=np.meshgrid(np.linspace(-1.,1.,45),np.linspace(.0,1.,27))
    patch(contour(u,v),g.HIDE,.17,.98,61.,transfer(u,v)[1])
    def border(a,b):
        q=np.linspace(-a,a,49)
        y=np.linspace(.5-b,.5+b,31)
        return np.vstack((contour(q,y[0]),contour(q[-1],y[1:]),contour(q[-2::-1],y[-1]),contour(q[0],y[-2::-1])))
    edge=border(1.,.5)
    patch(np.array([border(1.02,.522),edge]),g.PAD,.11,.448,65.)
    g.tube(edge,.629,g.PAD,8,wear=.58,color=1.71)
    thread(border(.947,.457),.33,3.49,g.CORD,.82)

    for k in range(4):
        x=[-.658,-.218,.218,.647][k]
        y=.491+.033*np.cos(k*2.17)
        wid=[.144,.156,.151,.136][k]
        depth=[.291,.348,.335,.283][k]
        # Superellipse with a curved top, inset moat and handsewn perimeter.
        a=np.linspace(0,tau,39)
        def oval(m):
            return np.sign(m)*np.abs(m)**.754
        dx=oval(np.sin(a))*wid
        dy=oval(np.cos(a))*depth
        def rim(extent,height):
            return surface(x+extent*dx,y+extent*dy,height)
        raised=np.stack([rim(r,h) for r,h in [(1.2,.11),(1.04,.267),(.96,1.19),(.841,2.23),
                     (.662,3.1),(.41,3.624),(.21,3.91),(.01,4.01)]])
        g.strip(raised,g.PAD,wear=.311,color=np.array([.21,.34,.93,1.18,1.24,1.32,1.48,1.46])[:,None],tex=54.)
        g.tube(rim(1.19,.153),.328,g.HIDE,6,wear=.348,color=.564)
        thread(rim(1.16,.268),.229,3.1,g.CORD,.529)
    for k in range(5):
        x=-.862+k*.432
        for t in ((.32,.483,.619) if k in [0,4] else (.236,.429,.612,.773)):
            hole(surface(x,t,.078),transfer(x,t)[1],rng.uniform(.874,1.032))

    if not tag:return
    # Short herringbone canvas repair, irregular ends including the loose fibres.
    def cloth(s,t,h=.0):
        a=-.38+.236*s+.037*t
        b=1.126+.0981*t-.022*s
        p,v=transfer(a,b)
        return p+v*(np.asarray(1.395+h)+1.2*np.clip((1.051-b)*15.,0,1))[...,None]
    u,v=np.meshgrid(np.linspace(-1.,1.,18),np.linspace(-1.,1.,12))
    patch(cloth(u,v),g.CANVAS,.33,1.19,42.)
    for k,x in enumerate(np.linspace(-.97,.97,19)):
        q=np.linspace(-rng.uniform(1.03,1.73),rng.uniform(1.04,1.75),19)
        d=np.clip((np.abs(q)-1.)*2.,0,1)
        path=cloth(x+.031*d*np.cos(8.*q+k),q,.24+.119*np.cos(17.*q+k*np.pi)+d*rng.uniform(.34,1.3))
        g.tube(path,.214-.148*d,g.CORD,5,wear=.31,color=rng.uniform(.514,1.39))
    for k,t in enumerate(np.linspace(-.98,.98,11)):
        q=np.linspace(-rng.uniform(1.01,1.24),rng.uniform(1.01,1.27),26)
        d=np.clip((np.abs(q)-1.)*5.,0,1)
        path=cloth(q,t+.053*d*np.sin(7.*q-k),.238-.121*np.cos(27.*q+k*np.pi)+d*.4)
        g.tube(path,.267-.148*d,g.CORD,5,color=rng.uniform(.44,1.05))
    for x in [-.84,.85]:
        thread(cloth(x,np.linspace(-.97,.97,17),.556),.268,2.49,g.CORD,1.1)



def nail(skin,path,tangent,normal,size,thumb):
    """Fit the plate to the actual pad, including its lateral curvature and free edge."""
    count=skin.shape[1]-1
    dist=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(path,axis=0),axis=-1))]
    dist=dist[-1]-dist
    length=(13.34 if thumb else 11.46)*size
    width=(6.12 if thumb else 5.37)*size
    row=np.argmin(abs(dist-length*.69))
    top=g.norm(normal-tangent*(tangent@normal))
    dirs=g.norm(skin[row]-path[row])
    centre=np.argmax(dirs[:-1]@top)
    dot=dirs[(centre+np.arange(-1,2))%count]@top
    centre+=np.clip((dot[0]-dot[2])/(2.*(dot[0]+dot[2]-2.*dot[1])-1e-8),-.48,.48)
    grid=skin[:,(np.arange(-count//2,count//2+1)+int(centre))%count]
    radius=np.linalg.norm(grid[:,count//2]-path,axis=1)
    def grab(u,v,rise):
        u,v=np.broadcast_arrays(u,v)
        # Trim the corners towards the nail bed. The distal rim is slightly skewed.
        reach=(length*(1.-v)+2.67+u*.36-length*.123*u**2*(1.-v)+1.08*v*u**2)
        e=np.interp(reach,dist[::-1],np.arange(len(dist))[::-1])
        rr=np.interp(reach,dist[::-1],radius[::-1])
        b=width*u*(1.-.231*(1.-v)**6-.111*v**7)
        a=count//2+(centre-int(centre))+np.arcsin(np.clip(b/np.maximum(rr,1.),-.91,.91))*(count/tau)
        shape=e.shape
        def query(d):
            return map_coordinates(d,[e.ravel(),a.ravel()],mode='nearest',order=3).reshape(shape)
        p=np.stack([query(d) for d in grid.transpose(2,0,1)],axis=-1)
        mid=np.stack([np.interp(reach,dist[::-1],q[::-1]) for q in path.T],axis=-1)
        out=g.norm(p-mid)
        return p+out*np.asarray(rise)[...,None],out
    u,v=np.meshgrid(np.linspace(-1.,1.,15),np.linspace(.0,1.,19))
    rise=.312+.512*(1.-u**2)*np.sin(.41+2.01*v)-.213*(1.-v)**5-.11*u**4
    bed,norm=grab(u,v,rise)
    pigment=.94+.161*np.sin(3.21*v)-.212*np.abs(u)**4
    pigment*=.914+.08*np.cos(u*11.+v*1.1)
    patch(bed,g.NAIL,wear=v,color=pigment,tex=26.,out=norm)
    edge=np.linspace(-1.,1.,21)
    # A thin silty line where grime collects, keratin lip, soft crescent cuticle.
    for sign in (-1,1):
        v=np.linspace(-.036,1.,25)
        g.tube(grab(sign*1.02,v,.132)[0],.39,g.SKIN,6,color=.26,tex=28.)
        g.tube(grab(sign*1.085,v,.082)[0],.448,g.SKIN,6,color=.899,tex=28.)
    g.tube(grab(edge,-.014,.18)[0],.376,g.SKIN,7,color=.57,tex=26.)
    g.tube(grab(edge,-.049,.04)[0],.442,g.SKIN,6,color=1.09,tex=26.)
    g.tube(grab(edge,1.04,.16)[0],.436,g.SKIN,7,color=.209,tex=22.)
    g.tube(grab(edge,.991,.441-.24*edge*edge)[0],.312,g.NAIL,7,color=.841,wear=.923,tex=27.)
    return int(round(centre))


def finger(path,radii,length,normal,tip_scale,base_axis,label):
    p,r,ry=g.section(path,np.asarray(radii)*tip_scale,.966,steps=6)
    count=26
    r=np.maximum(.17,r)
    ry=np.maximum(.15,ry)
    time=np.linspace(0.,1.,len(p))
    tone=.83+.17*np.cos(time*6.92)-.073*np.cos(time*21.)-.084*np.sin(time*29.)
    def vein(i,a):
        return 1.+.013*np.sin(7.*a+.35*i)+.009*np.sin(5.*a-.63*i)+.008*np.cos(11.*a+i*.141)
    cut=min(int(length*6),len(p)-8)
    d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=-1))]
    d=(d-d[cut])/max(1.,d[-1]-d[cut])
    # Faster half-cosine compression of the knuckle either side of the joint.
    fold=.4 if label!='Thumb' else .345
    r*=1.+.046*np.exp(-((d-fold)/.129)**2)-.018*np.exp(-((d-.58)/.143)**2)
    skin=g.tube(p,r,g.SKIN,count,ry=ry,u0=base_axis,distort=vein,
        color=tone[:,None],wear=np.clip(d[:,None]*.453+.52,0,1),tex=27.)
    H=(r+1.49+.43*np.sin(time*64.2)+.18*np.cos(time*31.))[:cut+1]
    H[-1]+=.31
    base=g.tube(p[:cut+1],H,g.HIDE,26,ry=H*1.017,u0=base_axis,distort=vein,tex=57.)
    direction=g.norm(p[cut+1]-p[cut-1])
    lip=p[cut]+np.array([-2.36,-1.69,-.8,.0,.54,.39,.11])[:,None]*direction
    cuff=g.tube(lip,H[-1]+np.array([-.37,.19,.38,.45,.17,-1.,-2.37]),g.PAD,26,
                u0=base_axis,wear=.468,tex=48.,color=np.array([.53,.81,1.13,1.14,1.38,.67,.39])[:,None])
    thread(cuff[2],.281,3.376,g.CORD,.78)
    welt(base[1:-1,2],.325,4.14)
    tangent=g.norm(p[-1]-p[-11])
    top=nail(skin,p,tangent,np.array(normal),tip_scale,label=='Thumb')
    ix=(top+np.arange(-5,6))%count
    for target in [fold-.092,fold-.035,fold+.041,fold+.108]:
        a=np.argmin(abs(d-target))
        if a<cut+1 or a>len(p)-12:continue
        row=skin[a,ix]
        out=g.norm(row-p[a])
        u=np.linspace(-1.,1.,11)
        delta=(.59*u*u+.171*np.sin(5.*u+a))[:,None]*g.norm(p[a+1]-p[a-1])
        pad=.05+.17*(1.-u*u)
        g.tube(row+delta-out*.079,pad,g.SKIN,6,color=.33,tex=29.)
        g.tube(row+delta+tangent*.401-out*.132,pad*1.63,g.SKIN,6,color=.921,tex=29.)
    k=max(cut-4,2)
    j=int(np.argmax((base[k,:-1]-p[k])@normal))
    hole(base[k,j],g.norm(base[k,j]-p[k]),.861)


def forearm():
    def layer(t,r,mat,count=56,ratio=1.066,**kw):
        q=np.array(t,float)
        return g.tube(np.c_[q*.006,q*-.023,q],r,mat,count,ry=np.array(r)*ratio,**kw)
    # Exposed, slightly tapering wrist. A few dark hairs turn with the forearm.
    skin=layer([-14.,-10.,-5.,3.,9.,14.,21.,29.,37.,48.,57.,61.],
               [2.,19.7,23.3,25.9,27.,27.667,28.27,29.33,30.36,31.2,32.,4.],g.SKIN,
               ratio=1.122,color=.771,wear=1.29,tex=40.)
    for k in range(244):
        s=rng.uniform(-np.pi,np.pi)
        a=rng.uniform(14.03,38.39)
        length=rng.uniform(3.21,8.64)
        u=np.array([0.,.32,.68,1.])
        t=a+u*length
        b=s+u*rng.normal(-.118,.064)+.017*np.sin(u*3.1)
        r=27.66+.115*(t-14.)+.66*np.sin(u*3.28)+u*.382
        p=np.c_[np.cos(b)*r+t*.006,np.sin(b)*r*1.122-t*.023,t]
        g.tube(p,[.078,.082,.061,.013],g.HIDE,3,u0=(0,1,0),color=rng.uniform(.39,1.13),tex=24.)

    cuff=layer([-29.,-23.,-17.,-11.,-8.,-6.,-.8,4.,7.,12.,16.,17.,17.3,15.8],
        [8.,24.67,27.56,29.63,28.,31.3,30.7,29.8,30.,29.9,29.9,29.7,28.3,26.24],g.HIDE,
        ratio=1.13,wear=.214)
    welt(cuff[5],.478,3.8)
    welt(cuff[11],.533,3.7)
    strap=layer([.37,.32,.6,1.18,2.,4.,8.,12.,14.,15.51,16.,15.82,14.67],
            [29.9,30.73,31.22,31.68,31.81,31.79,31.59,31.71,31.67,31.61,31.26,30.64,29.03],
            g.HIDE,72,ratio=1.131,wear=.42,tex=58.,
            color=np.array([.22,.39,1.31,1.754,1.43,1.302,1.39,1.21,1.18,1.71,1.61,.723,.43])[:,None])
    thread(strap[4],.264,3.2,g.CORD,.638)
    thread(strap[8],.264,3.16,g.CORD,.61)
    # Wrapped end and the single convex, old brass press stud.
    def tongue(x,y,h):
        a=np.pi*.708+x*.788-.15*y**4*(x+.1)**4
        r=31.92+np.asarray(h)
        return np.stack((r*np.cos(a),r*np.sin(a)*1.131,np.broadcast_to(8.13+y*7.23,np.shape(a))),axis=-1)
    u,v=np.meshgrid(np.linspace(-.97,1.,24),np.linspace(-1.,1.,13))
    h=.94*np.exp(-((u-.61)/.573)**2)
    patch(tongue(u,v,h),g.HIDE,.324,1.19,64.)
    tab=tongue(u,v,h)
    edge=np.vstack([tab[0],tab[1:,-1],tab[-1,-2::-1]])
    g.tube(edge,.534,g.PAD,7,wear=.481,color=1.57)
    thread(np.vstack([tab[1,1:-1],tab[2:-1,-2],tab[-2,-3:0:-1]]),.263,3.,g.CORD,.641)
    a=np.pi*.708+.422
    outward=g.norm(np.array([np.cos(a),np.sin(a)/1.131,0.]))
    centre=np.array([np.cos(a)*32.54,np.sin(a)*36.8,8.18])
    p=centre+np.array([-.83,.21,.6,.79,.981,1.198,1.4,1.75,2.,2.15,2.44,2.61,2.76])[:,None]*outward
    g.tube(p,[4.31,5.,5.46,5.51,5.18,4.87,4.6,4.58,4.49,4.21,3.3,2.8,.063],
         g.GOLD,28,u0=(0,0,1),wear=1.61,
         color=np.array([.21,.34,.479,.607,.567,.261,.93,1.317,1.113,1.11,1.04,.92,.886])[:,None],tex=19.)
    # Canvas bellows, double folded hem and narrow two-line seam.
    def bunch(i,a):
        return 1.+.092*np.sin(.663*i+1.93*np.sin(3.*a-.164*i))+.039*np.cos(.961*i+.718*np.cos(7.*a))+.018*np.sin(13.*a+i*.614)
    z=np.r_[41.,44.,48.,53.,np.linspace(57.,314.,61)]
    r=40.9+np.minimum((z-46.)/198.,1.)*25.39
    r[:5]=[31.3,34.4,36.,39.,42.61]
    body=layer(z,r,g.CANVAS,58,ratio=1.056,wear=.381,distort=bunch,tex=62.)
    welt(body[7:-3,11],.781,5.21)
    folded=layer([45.,41.,39.,38.7,38.7,39.6,40.5,41.9,43.2,48.,51.,54.,55.,56.,56.7,56.9,57.,58.,59.,63.],
        [31.,32.6,33.,35.1,37.3,38.9,39.9,40.4,40.64,41.9,42.4,42.73,42.8,42.6,42.7,41.6,41.7,43.,44.,43.6],
        g.CANVAS,64,wear=.396,tex=59.,ratio=1.06,distort=lambda i,a:1.+.012*np.cos(7.*a+i*.186)+.019*np.sin(5.*a+.13*i))
    g.tube(folded[6],.689,g.CANVAS,8,color=1.39,wear=.32,tex=58.)
    g.tube(folded[12],.529,g.HIDE,8,color=1.32,wear=.52,tex=69.)
    for i in [8,10,14]:thread(folded[i],.31,3.28,g.CORD,1.024)

    # Close the palm-facing opening exposed when the wrist bends.
    cap=np.stack((cuff[0],np.broadcast_to(cuff[0,:-1].mean(0),cuff[0].shape)))
    g.strip(cap,g.HIDE,wear=.214,st=cap[:,:,:2]/81.)
    g.N[-1][:]=g.norm((-.006,.023,-1.))
