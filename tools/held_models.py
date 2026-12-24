"""Assemble the first-person display meshes. Run after metalwork.py."""
from pathlib import Path
import numpy as np
from scipy.interpolate import CubicSpline
from make_rig import GLB
import flashlight as glove
import glovework as tailor

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'combat/models'
PARTS=ROOT/'.work/held'
OUT.mkdir(exist_ok=True,parents=True)


# Bind every detail (nail, seam, lining and skin) to the same phalanges
# using arclength along its digit, including the back of a curved tip.
JOINTS=[]
RANGES=[]


def start_hand():
    JOINTS[:]=[('Carpus',-1,np.zeros(3))]
    RANGES.clear()


def bind_digit(start,stop,path,label):
    p=np.asarray(path,dtype=float)
    distance=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]
    distance/=distance[-1]
    bank=len(JOINTS)
    at=[.083,.424,.735,.991] if label!='Thumb' else [.071,.477,.742,.982]
    positions=CubicSpline(distance,p,axis=0)(at)
    for k,joint in enumerate(positions):
        JOINTS.append((label+str(k),bank+k-1 if k else 0,joint))
    RANGES.append((start,stop,bank,p,distance,at))


def weights(v):
    ids=np.zeros((len(v),4),dtype='i')
    w=np.zeros((len(v),4))
    w[:,0]=1.
    for i,j,base,p,s,at in RANGES:
        points=v[i:j]*1000.
        seg=np.diff(p,axis=0)
        diff=points[:,None,:]-p[:-1]
        alpha=np.clip((diff*seg).sum(axis=-1)/np.sum(seg*seg,axis=1),0.,1.)
        delta=diff-seg[None]*alpha[...,None]
        index=(delta*delta).sum(axis=2).argmin(axis=1)
        time=s[index]+np.diff(s)[index]*alpha[np.arange(len(points)),index]
        ramp=np.clip(.5+(time[:,None]-np.array(at[:3]))/np.array([.213,.284,.274]),0,1)
        ramp=ramp*ramp*(3.-2*ramp)
        ids[i:j]=np.array([0,base,base+1,base+2])
        w[i:j]=np.c_[1.-ramp[:,0],ramp[:,0]-ramp[:,1],ramp[:,1]-ramp[:,2],ramp[:,2]]
    assert np.min(w)>-.00001 and np.max(np.abs(w.sum(1)-1))<.00001
    RANGES.clear()
    return np.hstack((ids,w))


def armature(scene):
    g=scene.g
    inv=[]
    for i,(name,parent,p) in enumerate(JOINTS):
        loc=(p-(JOINTS[parent][2] if parent>=0 else np.zeros(3)))*.001
        node=dict(name=name,translation=loc.tolist())
        children=[k for k,(_,parent_,_) in enumerate(JOINTS) if parent_==i]
        if children:node['children']=children
        g['nodes'].append(node)
        matrix=np.eye(4)
        matrix[:3,3]=-p*.001
        inv.append(matrix.T.ravel())
    g['skins']=[dict(name='DigitalFlexors',skeleton=0,joints=list(range(len(inv))),inverseBindMatrices=scene.accessor(inv))]
    g['scenes'][0]['nodes'].append(0)
    assert len(JOINTS)==21
    JOINTS.clear()


def package(label,sections):
    scene=GLB()
    g=scene.g
    g['asset']['generator']='Basement • gallery props'
    for k in ('skins','images','textures'):
        g.pop(k)
    g['materials']=[dict(name='Finish',pbrMetallicRoughness=dict(roughnessFactor=.45,metallicFactor=.55),doubleSided=True)]
    g['scenes']=[dict(name=label,nodes=[])]
    if JOINTS:armature(scene)
    total=0
    for name,v,f in sections:
        p=v[:,:3].astype('f')*.001
        n=v[:,3:6].copy()
        n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),.0000001)
        assert np.isfinite(v).all() and f.min()>=0 and f.max()<len(p),name
        assert np.min(np.linalg.norm(n,axis=1))>.998,name
        cols=v[:,6:9]
        uv=v[:,11:13]
        wear=v[:,9:11]
        shape=dict(POSITION=scene.accessor(p,ispos=True),NORMAL=scene.accessor(n),COLOR_0=scene.accessor(cols),
                   TEXCOORD_0=scene.accessor(uv),TEXCOORD_1=scene.accessor(wear))
        rigged=v.shape[1]>=21
        if rigged:
            shape['JOINTS_0']=scene.accessor(v[:,13:17],'H')
            shape['WEIGHTS_0']=scene.accessor(v[:,17:21])
        primitive=dict(attributes=shape,indices=scene.accessor(f.ravel(),'I'),material=0,mode=4)
        g['meshes'].append(dict(name=name,primitives=[primitive]))
        index=len(g['nodes'])
        g['nodes'].append(dict(name=name,mesh=len(g['meshes'])-1))
        if rigged:g['nodes'][-1]['skin']=0
        g['scenes'][0]['nodes'].append(index)
        tri=p[f]
        face=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
        positive=(np.sum(face*n[f].mean(axis=1),axis=1)>0).mean()
        print('%s/%s   %d faces  orientation %.4f  extent %s'%(label,name,len(f),positive,np.round(np.ptp(p,axis=0),4)))
        total+=len(f)
    scene.save(OUT/(label+'.glb'))
    print(label,total,'triangles')


def forged(label):
    src=np.load(PARTS/(label+'.npz'))
    return [(name[:-2],src[name],src[name[:-2]+'_f']) for name in src if name.endswith('_v')]


def clear():
    for batch in (glove.V,glove.N,glove.C,glove.UV,glove.ST,glove.F):
        batch.clear()
    glove.offset=0


def skin_piece(name):
    v,n,c,attr,uv=[np.vstack(cols) for cols in (glove.V,glove.N,glove.C,glove.ST,glove.UV)]
    f=np.vstack(glove.F)
    valid=np.linalg.norm(n,axis=1)>.55
    p=v[f]
    area=np.linalg.norm(np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]),axis=-1)
    f=f[(area>3.e-12)&valid[f].all(1)]
    ids,j=np.unique(f.ravel(),return_inverse=True)
    data=np.hstack((v*1000.,n,c,attr,uv))[ids]
    if RANGES:data=np.hstack((data,weights(v)[ids]))
    # A tight fold may turn a small, nearly collinear triangle inside out.
    tri=v[f]
    winding=np.sum(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])*n[f].mean(axis=1),axis=1)
    j=j.reshape(-1,3)
    j[winding<0]=j[winding<0,::-1]
    clear()
    return name,data,j.reshape(-1,3)


def wrinkle(i,a):
    return 1.+.017*np.sin(7.*a+.43*i)+.013*np.sin(5.*a-.89*i)+.009*np.cos(11.*a+i*.21)


sewn=tailor.welt


def digit(path,radii,length,normal,tip_scale=1.,base_axis=(0,1,0),label="Thumb"):
    first=glove.offset
    tailor.finger(path,radii,length,normal,tip_scale,base_axis,label)
    bind_digit(first,glove.offset,glove.section(path,radii,steps=6)[0],label)


def pistol_hand():
    start_hand()
    clear()
    # Carpals sit behind the curved backstrap. Radius and ulna reach the
    # lower-right of the view as a separate articulated sleeve.
    spine=[(31,-61,-19),(31,-62,-10),(32,-64,2),(32,-67,17),(31,-70,37),
           (29,-70,53),(26,-69,69),(29,-73,81),(34,-77,93),(37,-82,103)]
    px,rx,_=glove.section(spine,[1.,9.,14.,17.65,19.37,24.6,28.7,30.77,27.31,13.1],steps=4)
    ry=CubicSpline(np.arange(10),[1.4,19.,31.3,36.6,40.5,35.87,33.24,32.17,28.5,13.21])(np.linspace(0,9,len(px)))
    palm=glove.tube(px,rx,glove.HIDE,48,ry=ry,distort=wrinkle,wear=.16,tex=72.)
    sewn(palm[2:-2,10]+[.09,.29,.12])
    sewn(palm[3:-3,38]+[.16,-.33,.16])
    tailor.armour(palm,arc0=.219,arc1=.696)
    # The thumb's abductor forms a continuous curved saddle up to the hammer.
    arc,rx,ry=glove.section([(22,-43,26),(19,-43,44),(10,-43,55),(-4,-45,60),
                            (-13,-48,59),(-18,-50,47),(-18,-50,39)],
                            [3.,12.,16.8,17.1,14.9,10.55,2.1],1.27,3)
    web=glove.tube(arc,rx,glove.HIDE,28,u0=(0,1,0),ry=ry,distort=wrinkle,tex=64.)
    sewn(web[2:-1,6],.382)
    # Stagger the distal joints over the diagonal chequered wooden panel.
    for k in range(3):
        y=[-61.85,-81.12,-98.92][k]
        z=[-.13,5.83,10.83][k]
        tip=[44.6,50.7,43.05][k]
        path=[(34.1,y+1.26,z+24.),(32.76,y+.7,z+11.6),(29.2,y,z-1.42),
              (20.1,y-.2,z-9.78),(8.44,y-.9,z-13.),
              (-4.2,y-1.22,z-13.06),(-16.15,y-1.74,z-8.94),
              (-23.45,y-1.61,z+.82),(-26.48,y-.91,z+11.8),
              (-26.44,y-.36,(tip+z)*.5),(-26.57,y+.05,tip-13.16),
              (-26.19,y+.89,tip-7.06),(-25.73,y+1.12,tip-3.68),
              (-25.36,y+1.33,tip-1.17),(-25.22,y+1.43,tip)]
        digit(path,[6.,9.51,10.06,9.81,9.3,9.1,9.56,9.73,9.92,9.73,9.36,9.04,7.86,5.41,.331],6.21,
              (-1.,.04,.08),[1.,.934,.84][k],label=["Middle","Ring","Little"][k])
    thumb=[(9.,-74.05,78.),(-2.,-63.06,73.),(-13.53,-52.7,68.29),(-19.19,-42.14,63.89),
           (-21.8,-34.57,56.4),(-23.67,-30.04,47.38),(-24.4,-28.16,38.64),(-25.04,-29.12,29.93),
           (-25.26,-30.09,21.38),(-25.56,-31.03,13.23),(-25.84,-31.36,6.91),
           (-25.46,-31.52,3.98),(-25.41,-31.7,1.33),(-25.26,-31.67,.43)]
    digit(thumb,[5.2,14.,16.4,15.2,13.91,12.58,11.38,11.43,11.4,10.73,10.04,8.52,5.27,.25],6.05,(-.976,.237,.0),1.04)
    grip=skin_piece('Hand')
    # The index has its own deforming surface for trigger travel.
    pointer=[(35.81,-49.76,14.14),(36.55,-46.52,.83),(36.62,-42.8,-12.14),
             (34.55,-40.62,-25.1),(28.68,-40.81,-34.72),(20.6,-40.77,-41.33),
             (10.85,-41.84,-44.12),(.85,-42.68,-43.17),(-8.43,-43.12,-39.71),
             (-12.72,-43.51,-34.63),(-14.21,-43.82,-28.96),(-14.51,-44.71,-25.21),
             (-14.41,-44.93,-22.62),(-14.11,-45.14,-21.89)]
    digit(pointer,[5.1,10.07,10.11,9.95,9.14,8.91,8.8,8.56,8.61,8.51,8.29,7.14,4.59,.281],
          4.941,(-1.,.156,-.66),1.,label="Index")
    return [grip,skin_piece('Finger')]


def knife_hand():
    start_hand()
    clear()
    p,r,_=glove.section([(22,-.1,13),(24,-.7,21),(26,-1.,36),(28,-2.,61),
        (29,-2.14,89),(31,-5.,105),(35,-11.,122),(43,-14.,134),(49,-16.,145)],
        [1.71,7.63,13.2,14.61,17.38,21.5,26.42,24.51,3.54],steps=3)
    y=CubicSpline(np.arange(9),[2.,14.,21.,27.,28.46,32.12,33.48,29.52,3.41])(np.linspace(0,8,len(r)))
    palm=glove.tube(p,r,glove.HIDE,36,ry=y,distort=wrinkle,tex=71.)
    sewn(palm[2:-2,5]+[.36,.42,.19])
    sewn(palm[3:-3,29]+[.41,-.27,.0])
    tailor.armour(palm,across=True,arc0=.141,arc1=.663)
    for k in range(4):
        z=28.74+k*20.78
        tall=[1.,1.04,.94,.84][k]
        x=25.5+k*1.03
        path=[(x,3.8,z+1.82),(x,-8.,z+1.),(22.7,-17.71,z),
              (15.8,-25.1,z-1.09),(5.4,-28.08,z-2.13),(-6.19,-27.76,z-2.47),
              (-16.45,-22.75,z-3.1),(-22.95,-13.1,z-3.33),(-23.81,-2.54-k*.68,z-3.86),
              (-22.98,5.71-k*.97,z-4.3),(-21.34,11.31-k*1.13,z-4.5),
              (-20.77,13.5-k*1.13,z-4.64)]
        digit(path,[6.,9.71,10.,9.83,9.,8.66,8.95,9.23,9.04,8.,5.42,.39],
              7.46,(-1.,.04,.28),tall,(0,0,1),["Index","Middle","Ring","Little"][k])
    # Thumb presses into the first knuckle. Leather seam follows its saddle.
    thumb=[(34.81,10.18,102.2),(27.11,15.72,89.),(18.47,23.89,76.45),
          (7.19,29.9,68.39),(-4.33,30.85,59.9),(-14.76,29.15,51.57),
          (-21.27,24.31,43.73),(-24.68,19.82,37.14),(-25.77,14.97,31.89),
          (-25.66,11.65,29.11),(-25.61,10.08,28.54)]
    digit(thumb,[5.2,16.3,17.4,15.1,13.82,12.41,11.17,10.85,8.5,5.4,.29],5.98,
          (-1.,.73,.0),1.01,(0,0,1))
    arc=glove.section([(31.,21.23,92.),(21.,34.,83.),(12.,42.1,71.),
           (1.,43.26,64.),(-10.2,42.57,59.4),(-16.8,40.5,54.1)],[1.]*6,steps=4)[0]
    sewn(arc,.639)
    return [skin_piece('Hand')]



def support_hand():
    start_hand()
    clear()
    # The heel of the left hand fills the recess behind the right fingers.
    spine=[(-41,-73,-12),(-44.1,-74,-4),(-46.2,-79,9),(-45.8,-84,22),
           (-41.6,-89,38),(-38.3,-97,51),(-36.27,-107,67),
           (-36.1,-112,79),(-41.3,-118,88),(-50,-127,105),(-55.2,-129,109)]
    px,rx,_=glove.section(spine,[1.,9.2,12.67,15.92,16.91,21.37,26.24,29.52,28.77,26.3,1.3],steps=3)
    ry=CubicSpline(np.arange(11),[1.4,17.,26.8,31.7,34.8,32.13,29.75,28.,26.6,21.6,1.7])(np.linspace(0,10,len(px)))
    palm=glove.tube(px,rx,glove.HIDE,38,ry=ry,distort=wrinkle,wear=.274,tex=71.)
    sewn(palm[2:-2,15])
    sewn(palm[5:-3,24])
    tailor.armour(palm,side=-1,arc0=.167,arc1=.631)
    for k in range(4):
        y=-65.14-k*18.218
        z=-28.91+k*5.45
        x=-43.7+k*1.41
        path=[(x+2.6,y-2.6,z+49.),(x-1.6,y-1.1,z+34.),(x-.85,y,z+22.),
              (x+1.6,y,z+10.),(x+8.81,y-1.12,z+2.),(-21.11,y-1.5,z-1.319),
              (-8.91,y-1.71,z-2.361),(4.33,y-1.18,z-2.638),
              (16.3-1.36*k,y-1.51,z-.91),(23.16-2.04*k,y-1.6,z+2.34),
              (25.58-2.56*k,y-1.71,z+5.73),(26.965-2.97*k,y-1.92,z+8.71)]
        if k==3:
            path=[(x_,y_+.0,z_+4.4) for x_,y_,z_ in path]
        digit(path,[6.,9.94,10.64,10.33,9.99,9.61,9.2,9.06,8.52,7.89,5.63,.37],6.21,
            (.49,.15,-1.),[1.,1.02,.939,.83][k],label=['Index','Middle','Ring','Little'][k])
    arc,r,ry=glove.section([(-33.,-105.,69.1),(-36.07,-85.,51.92),(-39.21,-69.03,39.75),
                      (-41.,-57.61,22.17),(-42.11,-51.8,1.14)],
                      [7.6,17.1,17.8,14.4,5.1],1.26,4)
    mound=glove.tube(arc,r,glove.HIDE,31,u0=(1,0,0),ry=ry,distort=wrinkle,tex=69.)
    sewn(mound[2:-1,15])
    thumb=[(-43.8,-81.9,55.91),(-44.76,-65.7,38.39),(-44.36,-56.51,23.21),
           (-41.9,-51.38,6.12),(-37.92,-46.29,-7.2),(-33.7,-43.1,-20.4),
           (-29.45,-42.11,-33.5),(-25.52,-41.41,-43.8),(-22.45,-41.64,-50.21),
           (-21.6,-41.33,-52.5),(-21.1,-41.58,-54.1)]
    digit(thumb,[5.2,16.4,17.4,14.1,12.83,11.43,10.873,9.61,8.56,5.91,.384],4.78,(-.83,.571,-.03),1.05,label='Thumb')
    return [skin_piece('Hand')]


def torch_hand():
    # The flashlight is a separate prop. Mirror the hand before skinning
    # so both forearms can use the same positive-handed wrist basis.
    from scipy.spatial.transform import Rotation
    start_hand()
    clear()
    rotation=np.diag([-1.,1.,1.])@Rotation.from_euler('z',-.356).as_matrix()@np.diag([1.,-1.,1.])
    def rotate(v):
        t=np.clip((v[:,2]-137.)/54.,0.,1.)
        s=np.clip((v[:,2]-160.)/43.,0.,1.)
        v[:,:]=v@rotation.T
        v[:,0]+=13*t+17*s
        v[:,1]-=2*t
        v[:,2]+=2*t
        return v
    original=glove.fingertip
    names=iter(['Index','Middle','Ring','Little','Thumb'])
    def jointed(path,radii,length,size,angle):
        label=next(names)
        normal=(1.,.1,.0) if label!='Thumb' else (-.94,.76,.0)
        digit(path,radii,length,normal,1.,(0,0,1),label)
    glove.fingertip=jointed
    original_tube=glove.tube
    backs=[]
    def record(*args,**kw):
        surface=original_tube(*args,**kw)
        if not backs:backs.append(surface)
        return surface
    glove.tube=record
    glove.hand()
    glove.tube=original_tube
    tailor.armour(backs[0],across=True,arc0=.236,arc1=.748)
    glove.fingertip=original
    for v,n in zip(glove.V,glove.N):
        v[:]=rotate(v*1000.)*.001
        n[:]=n@rotation.T
    for _,_,_,p,_,_ in RANGES:rotate(p)
    for _,_,joint in JOINTS[1:]:rotate(joint.reshape(1,3))
    return [skin_piece('Hand')]


def sleeve():
    clear()
    tailor.forearm()
    return skin_piece('Sleeve')



def assemble():
    package('Pistol',forged('Pistol')+pistol_hand())
    package('Revolver',forged('Revolver')+pistol_hand())
    package('Support',support_hand())
    package('LanternHand',torch_hand())
    package('Sleeve',[sleeve()])
    package('Knife',forged('Knife')+knife_hand())
    package('Case',forged('Case'))


if __name__=='__main__':assemble()
