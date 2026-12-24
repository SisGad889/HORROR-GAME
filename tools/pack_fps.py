"""Prepare the supplied glTF meshes and the two sets of FPS motion for Godot.

No art from the second pack is copied. Its arm trajectory, elbow direction
and index flexion are expressed relative to that pack's own weapon at rest.
Run tools/import_fps.gd to store the result as a Godot resource.
"""
from pathlib import Path
import argparse
import json

import numpy as np
from scipy import sparse
from scipy.spatial.transform import Rotation

from fps_source import Source, BARREL, TIP, SIGHT, mounted, part, transform, rigid, isolate
from fps_textures import copy_maps

RATE=60
ROOT=Path(__file__).resolve().parents[1]
FINGERS=list(range(29,53))+list(range(57,81))
DIRECTIONS=np.diag([-1.,1.,-1.,1.])


def blocks(m):
    """Keep all 8,139 frame triangles, separating the trigger and safety blade."""
    v=transform(BARREL,m['POSITION'])
    _,weld=np.unique(np.rint(v*1.e6).astype(int),axis=0,return_inverse=True)
    a=weld.ravel()[m['tri']]
    graph=sparse.coo_matrix((np.ones(a.size),(a.ravel(),np.roll(a,1,1).ravel())),
                            shape=(weld.max()+1,)*2)
    n,ids=sparse.csgraph.connected_components(graph,directed=False)
    owners=ids[a[:,0]]
    out=np.zeros(len(a),bool)
    for k in range(n):
        include=owners==k
        vs=v[m['tri'][include]].reshape(-1,3)
        if (np.max(abs(vs[:,0]))<.007 and -.120<vs[:,2].min()<-.10
                and -.10<vs[:,2].max()<-.084 and vs[:,1].min()<-.06):
            out[include]=True
    assert out.sum()==1062, out.sum()
    return out


class Writer:
    def __init__(self,src,folder):
        self.target=folder
        self.src=src
        folder.mkdir(exist_ok=True,parents=True)
        self.data=open(folder/'fps.bin','wb')
        self.spec={'mesh':{},'clips':{},'rate':RATE,
                   'hierarchy':[[int(i),src.names[i],int(src.parent[i])] for i in src.joints],
                   'tip':TIP.tolist(),'sight':SIGHT}
        self.by_node={j:i for i,j in enumerate(src.joints)}
        from fps_contact import grips
        self.contacts=grips(src)
        self.ref=mounted(src,src.pose('Idle'))
        self.ref_mag=part(src,self.ref,88)
        self.ref_camera=DIRECTIONS@part(src,src.pose('Idle'),83)@DIRECTIONS
        self.weapon=np.linalg.inv(BARREL)

    def store(self,data,dtype='<f4'):
        a=np.array(data,dtype=dtype,order='C')
        info=[self.data.tell(),a.nbytes]
        self.data.write(a.tobytes())
        return info

    def matrices(self,values):
        return self.store(np.asarray(values)[...,:3,:].swapaxes(-2,-1))

    def geometry(self,name,index,mask=None):
        src=self.src.meshes[index]
        tri=src['tri'] if mask is None else src['tri'][mask]
        used,indices=np.unique(tri.ravel(),return_inverse=True)
        count=len(used)
        m=self.spec['mesh'][name]={'vertices':count,'triangles':len(tri)}
        points=src['POSITION'][used]
        normals=src['NORMAL'][used]
        tangent=src['TANGENT'][used].copy()
        if index:
            axes=self.ref_mag if index==3 else BARREL
            points=transform(axes,points)
            normals=normals@axes[:3,:3].T
            tangent[:,:3]=tangent[:,:3]@axes[:3,:3].T
        else:
            assert count==8193
            # Preserve the input weights. The only remapping isolates the
            # two thumb bones which are coupled in the original file.
            m['joints']=self.store(src['JOINTS_0'][used],'<i4')
            w=src['WEIGHTS_0'][used]
            m['weights']=self.store(w/w.sum(1,keepdims=True))
        m['v']=self.store(points)
        m['n']=self.store(normals)
        m['t']=self.store(tangent)
        m['uv']=self.store(src['TEXCOORD_0'][used])
        m['indices']=self.store(indices.reshape(-1,3)[:,[0,2,1]],'<i4')

    def body(self):
        trigger=blocks(self.src.meshes[1])
        self.geometry('Skin',0)
        self.geometry('Frame',1,~trigger)
        self.geometry('Trigger',1,trigger)
        self.geometry('Slide',2)
        self.geometry('Magazine',3)
        w=self.src.meshes[0]
        used=np.unique(w['JOINTS_0'][w['WEIGHTS_0']>0.])
        offsets=self.src.inverse.copy()
        for i in range(len(offsets)):
            if i not in used:offsets[i]=np.eye(4)
        assert np.allclose(np.linalg.det(offsets[:,:3,:3]),1.,atol=.00005)
        self.spec['bind']=self.matrices(offsets)
        self.local=np.linalg.inv(self.ref[self.src.parent[FINGERS]])@self.ref[FINGERS]

    def hold(self,pose):
        # Forearm chain, wrists, and weapon roots in gun space. Only rotations
        # on the children of the two hands can vary from frame to frame.
        frame=np.tile(np.eye(4),(90,1,1))
        frame[11:25]=pose[11:25]
        frame[28]=pose[28]
        frame[56]=pose[56]
        fingers=np.linalg.inv(pose[self.src.parent[FINGERS]])@pose[FINGERS]
        drift=np.linalg.norm(fingers[:,:3,3]-self.local[:,:3,3],axis=1).max()
        if drift>.00005:raise ValueError(f'Bone length mismatch of {drift}m')
        fingers[:,:3,3]=self.local[:,:3,3]
        frame[FINGERS]=fingers
        return frame

    def record(self,key,poses):
        self.spec['clips'][key]=[len(poses),self.matrices(poses)]

    def animated(self,key):
        poses=[]
        for k in range(round(RATE*self.src.duration(key))+1):
            t=k/RATE
            world=self.src.pose(key,t)
            pos=mounted(self.src,world)
            f=self.hold(pos)
            # Zero-centre the pose so changing the grip or ADS cannot change
            # the sight line. The authored Fire root is deliberately stripped.
            ref=DIRECTIONS@part(self.src,world,83)@DIRECTIONS
            if key!='Fire':
                f[0]=np.linalg.inv(self.ref_camera)@ref
            f[1]=part(self.src,pos,84)@self.weapon
            f[2]=part(self.src,pos,88)@np.linalg.inv(self.ref_mag)
            if np.linalg.norm(f[2,:3,3])<.0005:f[2]=np.eye(4)
            f[3]=pos[86]
            poses.append(f)
        # Register the left palm only during contact. Move its three
        # sleeve twists with it and preserve the magazine and thumb tracks.
        contact = self.hold(self.contacts['Grip'])
        for i, f in enumerate(poses):
            mix = 1.
            if key.startswith("Reload"):
                # The hand is clear after the first six samples. Restore
                # contact only once the magazine/slide action is complete.
                last = 85 if key == 'Reload_full' else 66
                mix = np.clip(max(1-i/6.,(i-last)/(len(poses)-last-2)),0.,1.)
                mix = mix*mix*(3.-2.*mix)
            if mix>0:
                initial = f[28].copy()
                for j in range(28,53):
                    a,b = f[j],contact[j]
                    delta = Rotation.from_matrix(a[:3,:3].T@b[:3,:3]).as_rotvec()
                    a[:3,:3] = a[:3,:3]@Rotation.from_rotvec(mix*delta).as_matrix()
                    if j==28:a[:3,3] += mix*(b[:3,3]-a[:3,3])
                f[11:18] = (f[28]@np.linalg.inv(initial))@f[11:18]
            # Fix the glove to the backstrap throughout the mechanical
            # travel. Preserve only the authored thumb release relative to
            # its new rest. Neither wrist inherits the slide translation.
            f[18:25] = (contact[56]@np.linalg.inv(f[56]))@f[18:25]
            f[56:77] = contact[56:77]
            for j in range(77,80):
                idle = self.local[FINGERS.index(j)]
                f[j,:3,:3] = contact[j,:3,:3]@idle[:3,:3].T@f[j,:3,:3]
        self.record(key,poses)

    def single(self,src,key):
        poses=[]
        idle=src.pose('Idle')
        align=np.linalg.inv(idle[49])@idle[51]
        gun_axes=np.eye(4)
        gun_axes[:3,:3]=np.stack((-np.eye(3)[0],-np.eye(3)[2],-np.eye(3)[1]),axis=1)
        neutral=rigid(idle[51])@gun_axes
        for k in range(round(RATE*src.duration(key))+1):
            raw=src.pose(key,k/RATE)
            # Track the frame, never the recoiling slide.
            carrier=rigid(raw[49]@align)@gun_axes
            rel=np.linalg.inv(neutral)@carrier
            j=np.linalg.inv(carrier)
            forearm=j[:3,:3]@(raw[31,:3,3]-raw[32,:3,3])
            forearm/=np.linalg.norm(forearm)
            bend=np.linalg.inv(raw[37])@raw[38]
            base=np.linalg.inv(idle[37])@idle[38]
            angle=Rotation.from_matrix(base[:3,:3].T@bend[:3,:3]).as_rotvec()[0]
            transfer=np.eye(4)
            transfer[:3,3]=forearm
            transfer[:3,:3]=Rotation.from_rotvec([0.,0.,-angle]).as_matrix()
            poses.append([rel if key!='Fire' else np.eye(4),transfer])
        self.record('Solo_'+key,poses)

    def extras(self):
        from fps_utility import grips as utility
        from fps_wheel import grips as wheel
        poses={**utility(self.src),**wheel(self.src),**self.contacts}
        for name,value in poses.items():
            f=self.hold(value)
            for wrist,span in ((28,slice(11,18)),(56,slice(18,25))):
                delta=value[wrist]@np.linalg.inv(self.ref[wrist])
                f[span]=delta@self.ref[span]
            self.record(name,[f])
        for name in ['LanternHand','Knife','Wheel']:
            assert name in self.spec['clips']

    def close(self):
        self.data.close()
        (self.target/'fps.json').write_text(json.dumps(self.spec,indent=2))
        print('Geometry',[(k,v['vertices'],v['triangles']) for k,v in self.spec['mesh'].items()])
        print('Clips',[(k,v[0]) for k,v in self.spec['clips'].items()])


def pack(a,b,dest,textures=False):
    if textures:copy_maps(a)
    src=Source(a)
    isolate(src)
    w=Writer(src,dest)
    w.body()
    for key in src.animations:w.animated(key)
    solo=Source(b)
    for key in ['Idle','Fire','Hide','Unhide']:w.single(solo,key)
    w.extras()
    w.close()


if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('primary',type=Path)
    ap.add_argument('single',type=Path)
    ap.add_argument('--out',type=Path,default=ROOT/'.work/fps/build')
    ap.add_argument('--textures',action='store_true')
    cmd=ap.parse_args()
    pack(cmd.primary,cmd.single,cmd.out,cmd.textures)

