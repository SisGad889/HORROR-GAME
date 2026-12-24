"""Read the supplied Cransh FPS pistol glTF in its native coordinate space."""
from pathlib import Path
import json
import zipfile

import numpy as np
from scipy.spatial.transform import Rotation


def compose(translation,rotation,scale):
    frame=np.eye(4)
    frame[:3,:3]=Rotation.from_quat(rotation).as_matrix()*scale
    frame[:3,3]=translation
    return frame


def transform(frame,vertices):
    return vertices@frame[:3,:3].T+frame[:3,3]


class Source:
    def __init__(self,path):
        if path.suffix=='.zip':
            with zipfile.ZipFile(path) as a:
                self.spec=json.loads(a.read('scene.gltf'))
                self.buffer=a.read('scene.bin')
        else:
            self.spec=json.loads((path/'scene.gltf').read_bytes())
            self.buffer=(path/'scene.bin').read_bytes()
        doc=self.spec
        self.nodes=doc['nodes']
        self.names=[node['name'] for node in self.nodes]
        self.parent=np.full(len(self.nodes),-1)
        self.trs=[]
        self.base=[]
        for i,node in enumerate(self.nodes):
            for j in node.get('children',[]):
                self.parent[j]=i
                assert i<j
            trs=[np.array(node.get('translation',[0.,0.,0.])), np.array(node.get('rotation',[0.,0.,0.,1.])),
                 np.array(node.get('scale',[1.,1.,1.]))]
            self.trs.append(trs)
            self.base.append(np.array(node['matrix']).reshape(4,4).T if 'matrix' in node else compose(*trs))
        self.base=np.array(self.base)
        skin,=doc['skins']
        self.joints=np.array(skin['joints'])
        self.inverse=self.read(skin['inverseBindMatrices']).reshape(-1,4,4).transpose((0,2,1))
        self.meshes=[]
        for mesh in doc['meshes']:
            primitive,=mesh['primitives']
            data={name:self.read(acc) for name,acc in primitive['attributes'].items()}
            data['tri']=self.read(primitive['indices']).reshape(-1,3)
            data['joint']=self.joints[data['JOINTS_0']]
            self.meshes.append(data)
        self.animations={}
        for anim in doc['animations']:
            name=anim['name'].split('|')[-1].removeprefix('FPS_Pistol_')
            tracks={}
            for c in anim['channels']:
                s=anim['samplers'][c['sampler']]
                assert s.get('interpolation','LINEAR')=='LINEAR'
                t=c['target']
                path=t['path']
                inp=self.read(s['input']).ravel()
                val=self.read(s['output'])
                if path=='rotation':
                    sign=np.where((val[1:]*val[:-1]).sum(1)<0.,-1.,1.)
                    val[1:]*=np.cumprod(sign)[:,None]
                tracks[(t['node'],path)]=(inp,val)
            self.animations[name]=tracks

    def read(self,index):
        acc=self.spec['accessors'][index]
        view=self.spec['bufferViews'][acc['bufferView']]
        n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[acc['type']]
        t=np.dtype({5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[acc['componentType']])
        offset=view.get('byteOffset',0)+acc.get('byteOffset',0)
        data=np.ndarray((acc['count'],n),t,self.buffer,offset,(view.get('byteStride',n*t.itemsize),t.itemsize))
        if acc.get('normalized',False):
            return data/np.iinfo(t).max
        return data.astype(float if t.kind=='f' else np.int64)

    def duration(self,name):
        return max(inp[-1] for inp,val in self.animations[name].values())

    def pose(self,clip=None,time=0.,local=False):
        frame=self.base.copy()
        if clip is not None:
            current={}
            for (i,key),(knots,data) in self.animations[clip].items():
                a=min(len(knots)-2,max(0,knots.searchsorted(time)-1))
                ratio=np.clip((time-knots[a])/(knots[a+1]-knots[a]),0.,1.)
                point,end=data[a:a+2]
                if key=='rotation' and point@end<.99995:
                    angle=np.arccos(np.clip(point@end,0.,1.))
                    val=(point*np.sin((1.-ratio)*angle)+end*np.sin(ratio*angle))/np.sin(angle)
                else:
                    val=point+ratio*(end-point)
                parts=current.setdefault(i,self.trs[i].copy())
                parts[('translation','rotation','scale').index(key)]=val
            for i,parts in current.items():frame[i]=compose(*parts)
        if not local:
            for i,j in enumerate(self.parent):
                if j>=0:frame[i]=frame[j]@frame[i]
        return frame

    def skin(self,pose,index):
        mesh=self.meshes[index]
        palette=pose[self.joints]@self.inverse
        matrix=np.einsum('nk,nkij->nij',mesh['WEIGHTS_0'],palette[mesh['JOINTS_0']])
        p=mesh['POSITION']
        return np.einsum('nij,nj->ni',matrix[:,:3,:3],p)+matrix[:,:3,3]




# Raw frame points along +Z and the player's right is -X. The shooting
# frame has its origin on the bore in the plane of the rear sight.
# Centre of the 73 inner-rim vertices, independent of the lower guide rod.
BORE_X=-.000387
BORE_Y=.034696
BACK=-.080210
BARREL=np.diag([-1.,1.,-1.,1.])
BARREL[:3,3]=[BORE_X,-BORE_Y,BACK]
TIP=np.array([.0,.0,-.19303])
SIGHT=.01767


def rigid(m):
    """Repair float32 roundoff in the FBX to glTF rotation matrices."""
    result=m.copy()
    result[..., :3,:3]=Rotation.from_matrix(m[..., :3,:3].reshape(-1,3,3)).as_matrix().reshape(m[..., :3,:3].shape)
    return result


def part(src,frame,idx):
    return rigid(frame[idx]@src.inverse[np.flatnonzero(src.joints==idx)[0]])


def relative(src,frame):
    """Native world joints in the model-local frame used by Godot."""
    basis=BARREL@np.linalg.inv(part(src,frame,83))
    return basis@rigid(frame[7:])


def mounted(src,frame):
    """All 99 original nodes indexed directly, rest or clip, in metres."""
    basis=BARREL@np.linalg.inv(part(src,frame,83))
    out=frame.copy()
    out[7:90]=basis@rigid(frame[7:90])
    return out


def isolate(src):
    """A few right thumb vertices had 1–3% of the left thumb's weights.
    Transfer those influences to their mirrored joint so that the hands
    can move independently when the left arm releases the magazine.
    """
    skin=src.meshes[0]
    ids=skin['joint']
    across=(skin['POSITION'][:,0,None]<0.)&(ids==49)&(skin['WEIGHTS_0']>0.)
    assert np.count_nonzero(across) in (0,15)
    ids[across]=77
    skin['JOINTS_0'][across]=int(np.flatnonzero(src.joints==77)[0])

