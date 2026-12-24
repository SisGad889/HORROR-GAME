"""Independent geometric and motion checks for the converted sidearms. Distances below are mm."""
from pathlib import Path
import argparse
import json
import tempfile
import numpy as np
from fit_guns import Scene, apply, extract, GROUPS, REV_SCALE, ROOT

POSE = {
    'Pistol':dict(bore=0., lip=-133.60222, flash=-135.38, sight=14.30, post=-116.52321,
                  trigger=[0.,-28.629,-33.335], pull=-.18, hammer=[0.,-21.388,41.742], cock=.803),
    'Revolver':dict(bore=22., lip=-229.51008, flash=-229.51, sight=44.20, post=-216.21545,
                    trigger=[0.,-21.755,-44.536], pull=-.12, hammer=[0.,2.132,-4.387], cock=.814),
}
AXLE=np.array([0.,8.57,-54.87134])
HINGE=np.array([-3.44676,-19.95323,-97.41871])


def check(ok,what):
    if not ok:
        raise AssertionError(what)


def pivot(axis,angle,pin=(0.,0.,0.)):
    mat=np.eye(4)
    i,j=(axis+1)%3,(axis+2)%3
    mat[i,i]=mat[j,j]=np.cos(angle)
    mat[i,j],mat[j,i]=-np.sin(angle),np.sin(angle)
    mat[:3,3]=pin-mat[:3,:3]@pin
    return mat


def line(tris,axis,at):
    # Barycentric ray intersections in the plane normal to the selected axis.
    u,v=[k for k in range(3) if k!=axis]
    x,y=at
    inside=((tris[:,:,u].min(1)<=x)&(tris[:,:,u].max(1)>=x)&
            (tris[:,:,v].min(1)<=y)&(tris[:,:,v].max(1)>=y))
    a,b,c=tris[inside].transpose(1,0,2)
    e,f=b-a,c-a
    d=e[:,u]*f[:,v]-e[:,v]*f[:,u]
    d[np.abs(d)<1.e-10]=np.nan
    i=((x-a[:,u])*f[:,v]-(y-a[:,v])*f[:,u])/d
    j=((y-a[:,v])*e[:,u]-(x-a[:,u])*e[:,v])/d
    ok=(i>=-1.e-7)&(j>=-1.e-7)&(i+j<=1.0000001)
    return np.sort((a[:,axis]+i*e[:,axis]+j*f[:,axis])[ok])


def bounds(t):
    return np.stack((t.min((0,1)),t.max((0,1))))


def uv_faces(scene,keys):
    chunks=[]
    for key in keys:
        _,p=scene.primitives[key]
        f=scene.accessor(p['indices']).reshape(-1,3)
        tex=scene.accessor(p['attributes']['TEXCOORD_0'])
        chunks.append(tex[f].reshape(-1,6))
    # Preserve triangle corners, repeated values and winding during group reordering.
    return np.sort(np.ascontiguousarray(np.vstack(chunks),dtype='<f4').view('V24').ravel())


def edge_lengths(t):
    return np.sort(np.linalg.norm(t-np.roll(t,1,axis=1),axis=2).ravel())


def conservation(src,dst,label,keys,parts):
    src_triangles=np.concatenate([src.triangles(k) for k in src.primitives])
    dst_triangles=np.concatenate(list(parts.values()))
    src_mm=src_triangles*(1000. if label=='Pistol' else REV_SCALE)
    a,b=edge_lengths(src_mm),edge_lengths(dst_triangles)
    check(a.shape==b.shape,'triangle count')
    error=float(np.max(np.abs(a-b)))
    check(error<.00005,'edge length conservation')
    check(np.array_equal(uv_faces(src,src.primitives),uv_faces(dst,keys)), 'source UV triangle conservation')
    return dict(triangles=len(dst_triangles), max_edge_change_mm=error, uv_triangles_match=True)


def sight(parts,c):
    total=np.concatenate(list(parts.values()))
    lip=total[:,:,2].min()
    check(abs(lip-c['lip'])<.001,'front lip position')
    rim=total.reshape(-1,3)
    rim=rim[rim[:,2]<lip+.001]
    x,y=rim[:,:2].T
    # Fit the circular lip(s) to account for the original polygon sampling pattern.
    radii=np.hypot(x,y-c['bore'])
    mask=np.abs(radii-radii.max())<.05
    A=np.stack([2*x,2*y,np.ones_like(x)],axis=1)
    center=np.linalg.lstsq(A[mask],(x*x+y*y)[mask],rcond=None)[0][:2]
    check(np.linalg.norm(center-[0.,c['bore']])<.02,'bore centre')
    hits=line(total,2,(0.,c['sight']))
    check(len(hits)>0 and abs(hits[-1]-c['post'])<.005,'ADS ray must first touch the front post')
    for s in (-1,1):
        inside=line(total,2,(s*.75,c['sight']))
        outside=line(total,2,(s*2.,c['sight']))
        check(not len(inside) or inside[-1]<lip+65,'notch blocked')
        check(len(outside)>0 and outside[-1]>lip+100,'notch side missing')
    return dict(lip_mm=[*center,lip],flash_gap_mm=float(lip-c['flash']),front_post_z_mm=hits[-1])


def contacts(scene,parts,c):
    original=bool(scene.by_name('Finger'))
    hand_key=scene.by_name('Finger' if original else 'SkinHand')[0]
    index=next(i for i,n in enumerate(scene.nodes) if n.get('name')=='Index3')
    points=[]
    for pull in np.linspace(0.,1.,11):
        pose=scene.pose({f'Index{i}':pivot(1,pull*.171*w) for i,w in enumerate([-.062,.44,.689])})
        hand=scene.triangles(hand_key,pose)*1000.
        trigger=apply(pivot(0,pull*c['pull'],c['trigger']),parts['Trigger'])
        gap=[]
        for x,y in [(0.,-42.7),(-2.,-42.7),(2.,-42.7),(0.,-45.2),(0.,-40.2)]:
            face=line(trigger,2,(x,y))
            pad=line(hand,2,(x,y))
            pad=pad[(pad<-20.)&(pad>-65.)]
            if len(face) and len(pad):
                gap.append(face[0]-pad[-1])
        check(len(gap)>0,'index finger does not cross the trigger plane')
        if original:
            check(abs(gap[0])<.5,'centre of pad missed the moving trigger')
        else:
            check(min(abs(x) for x in gap)<.8,'fitted index missed the moving trigger')
        points.append(dict(pull=pull,pad_z_gap_mm=gap[0],near_gap_mm=min(gap,key=abs),
                           tip_mm=pose[index][:3,3]*1000.))
    travel=np.linalg.norm(points[0]['tip_mm']-points[-1]['tip_mm'])
    check(travel>4.,'index chain does not move')
    head=apply(pivot(0,c['cock'],c['hammer']),parts['Hammer'])
    check(head[:,:,1].max()<c['sight'],'cocked hammer obstructs sight line')
    return dict(surface='Finger' if original else 'SkinHand',tip_travel_mm=travel,samples=points)


def pistol(parts,c):
    rest=np.concatenate(list(parts.values()))
    back=np.concatenate([t+[0.,0.,31.] if role=='Slide' else t for role,t in parts.items()])
    z=line(back,2,(0.,c['sight']))[-1]
    check(abs(z-c['post']-31.)<.005,'front sight did not follow slide')
    check(abs(back[:,:,2].min()-c['lip'])<.001,'muzzle moved with slide')
    closed=line(rest,1,(0.,-13.))[-1]
    opened=line(back,1,(0.,-13.))[-1]
    check(closed>9. and opened<0.,'ejection port did not open')
    magazine=bounds(parts['Magazine']+[0.,-116.,32.])
    check(magazine[1,1]<bounds(parts['Frame'])[0,1],'magazine does not clear grip')
    return dict(port_surface_y_mm=[closed,opened],magazine_withdrawn_mm=magazine,slide_post_z_mm=z)


def revolver(parts,c):
    crane=pivot(2,2.033,HINGE)
    crane[0,3]-=6.
    opened=apply(crane,AXLE)
    check(opened[0]<-34.,'cylinder did not swing clear')
    slots=[]
    for j in range(6):
        part=parts[f'Round{j}']
        center=bounds(part).mean(0)
        turn=pivot(2,j*np.pi/3,AXLE)
        locked=apply(turn,center)
        error=np.linalg.norm(locked[:2]-[0.,c['bore']])
        check(error<.0001,f'round {j} not aligned when indexed')
        wall=line(parts['Cylinder'],0,center[1:])
        shell=line(part,0,center[1:])
        gaps=np.array([shell.min()-wall[wall<center[0]].max(),wall[wall>center[0]].min()-shell.max()])
        check(gaps.min()>0 and gaps.max()<.5,'round does not fit its chamber')
        ejected=apply(crane@turn,center)+[0.,0.,41.]
        check(ejected[2]>-11.,'case did not clear the cylinder')
        slots.append(dict(index=j,center_mm=center,xy_error_mm=error,side_clearance_mm=gaps))
    return dict(open_axle_mm=opened,chambers=slots)


def encode(x):
    return x.tolist() if isinstance(x,np.ndarray) else x.item()


def negative_controls(label,parts,c):
    def reject(f,changed,expected):
        try:
            f({**parts,**changed},c)
        except AssertionError as exc:
            if expected not in str(exc):
                raise
        else:
            raise AssertionError('Expected validation to reject '+expected)

    try:
        sight(parts,{**c,'sight':c['sight']+4.})
    except AssertionError as exc:
        check('ADS ray' in str(exc),'wrong validation rejected the raised sight')
    else:
        raise AssertionError('Validation did not detect a missed front post')
    if label=='Pistol':
        reject(pistol,{'Slide':parts['Slide']+[0.,0.,1.5]},'front sight did not follow slide')
    else:
        reject(revolver,{'Round4':parts['Round3']},'round 4 not aligned')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--archives',type=Path,default=Path.home()/'Downloads')
    parser.add_argument('--models',type=Path,default=ROOT/'.work/models/guns/out')
    parser.add_argument('--negative-controls',action='store_true')
    args=parser.parse_args()
    report={}
    with tempfile.TemporaryDirectory(dir=ROOT/'.work/models/guns') as temp:
        extract(args.archives,Path(temp))
        for label,names in GROUPS.items():
            src=Scene(Path(temp)/label/('scene.gltf' if label=='Pistol' else '4.gltf'))
            dst=Scene(args.models/(label+'.glb'))
            keys=[dst.by_name(k)[0] for k in names]
            parts={n:dst.triangles(k)*1000. for n,k in zip(names,keys)}
            c=POSE[label]
            if args.negative_controls:
                negative_controls(label,parts,c)
            report[label]=dict(source=conservation(src,dst,label,keys,parts),
                sights=sight(parts,c),index=contacts(dst,parts,c),
                motion=(pistol if label=='Pistol' else revolver)(parts,c))
    print(json.dumps(report,indent=2,default=encode,allow_nan=False))


if __name__=='__main__':
    main()
