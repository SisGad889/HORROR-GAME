"""Generate the skinned GLB and the matching physical data. No animation clips."""
import io
import json
from pathlib import Path
import struct
import numpy as np
from PIL import Image,ImageDraw
from scipy.spatial.transform import Rotation
from surface_detail import attributes
from digit_envelopes import build as digit_hulls
from drool_pins import resolve
from anatomy import BUILD_SCALE, EYES, Rig
from skin_weights import Painter
from fold_envelopes import skin_points

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/creature'
TEMP=ROOT/'.work'


class GLB:
    def __init__(self):
        self.binary=bytearray()
        self.g=dict(asset={'version':'2.0','generator':'Basement anatomy pipeline'},
                    buffers=[],bufferViews=[],accessors=[],meshes=[],nodes=[],materials=[],
                    images=[],textures=[],skins=[],scenes=[],scene=0)

    def buffer(self,b):
        self.binary.extend(b'\0'*(-len(self.binary)%4))
        entry=dict(buffer=0,byteOffset=len(self.binary),byteLength=len(b))
        self.g['bufferViews'].append(entry)
        self.binary.extend(b)
        return len(self.g['bufferViews'])-1

    def accessor(self,arr,dtype='f',ispos=False):
        a=np.asarray(arr,dtype=dtype)
        shape=1 if a.ndim==1 else a.shape[1]
        typ={1:'SCALAR',2:'VEC2',3:'VEC3',4:'VEC4',16:'MAT4'}[shape]
        entry=dict(type=typ,bufferView=self.buffer(a.tobytes()),componentType={'H':5123,'I':5125,'f':5126}[dtype],count=len(a))
        if ispos:
            entry['min']=a.min(0).tolist()
            entry['max']=a.max(0).tolist()
        self.g['accessors'].append(entry)
        return len(self.g['accessors'])-1

    def texture(self,name,b):
        self.g['images'].append(dict(name=name,mimeType='image/jpeg',bufferView=self.buffer(b)))
        self.g['textures'].append(dict(source=len(self.g['images'])-1))
        return dict(index=len(self.g['textures'])-1)

    def save(self,path):
        self.binary.extend(b'\0'*(-len(self.binary)%4))
        self.g['buffers']=[dict(byteLength=len(self.binary))]
        data=json.dumps(self.g,separators=(',',':')).encode()
        data+=b' '*(-len(data)%4)
        with open(path,'wb') as f:
            f.write(struct.pack('<4sIII4s',b'glTF',2,28+len(data)+len(self.binary),len(data),b'JSON'))
            f.write(data)
            f.write(struct.pack('<I4s',len(self.binary),b'BIN\0'))
            f.write(self.binary)


def add_materials(g):
    with open(ROOT/'tools/source/BasementCrawler.glb','rb') as f:
        n=struct.unpack('<4sIII4s',f.read(20))[3]
        desc=json.loads(f.read(n))
        start=f.tell()+8
        images={}
        for im in desc['images']:
            bv=desc['bufferViews'][im['bufferView']]
            f.seek(start+bv.get('byteOffset',0))
            images[im['name'].split('_')[-1]]=f.read(bv['byteLength'])
    pbr=dict(baseColorTexture=g.texture('CrawlerSkin',images['basecolor']),metallicRoughnessTexture=g.texture('CrawlerMoisture',images['rm']))
    g.g['materials']=[
        dict(name='Flesh',pbrMetallicRoughness=pbr,normalTexture=g.texture('CrawlerDetail',images['normal'])),
        dict(name='Cornea',pbrMetallicRoughness=dict(baseColorFactor=[.60,.54,.51,1.],roughnessFactor=.14,metallicFactor=.0)),
        dict(name='Eyelid',pbrMetallicRoughness=dict(baseColorFactor=[.24,.08,.096,1.],roughnessFactor=.36,metallicFactor=.0),doubleSided=True)
    ]


def eye_surface(rig,lids=False):
    vs=[];ns=[];fs=[];uv=[];joints=[]
    for i,(*center,r) in enumerate(EYES):
        for side in ([1,-1] if lids else [0]):
            bone = ('Eye' if not side else ('LidUpper' if side>0 else 'LidLower'))+str(i)
            j=list(rig.bones.keys()).index(bone)
            start=len(vs)
            nu,nv=(36,18) if lids else (64,48)
            for u in range(nu+1):
                a=(u/nu-.5)*np.pi*.999
                c=np.cos(a)
                for k in range(nv+1):
                    t=k/nv
                    if side:
                        b=side*((.695 if side>0 else .307)+1.08*t)
                        rad=r+.006+.0045*np.exp(-((t-.05)/.048)**2)+.001*np.sin(t*46.)*np.sin(np.pi*t)
                        if k==0: rad-=.0058
                        st=(u/nu,t)
                    else:
                        b=(t-.5)*2*np.pi
                        rad=r+.0018+.0025*np.exp(-(a*a+b*b)*14.)
                        st=(.5+.5*np.sin(a),.5-.5*c*np.sin(b))
                    n=np.array([np.sin(a),c*np.sin(b),c*np.cos(b)])
                    if side:
                        n=Rotation.from_euler('z',.126).apply(n)
                    vs.append(center+n*rad)
                    ns.append(n)
                    joints.append([j,0,0,0])
                    uv.append(st)
                    p=start+u*(nv+1)+k
                    if u and k:
                        a0,b0,c0,d0=p-nv-2,p-1,p,p-nv-1
                        if side<0: b0,d0=d0,b0
                        fs.extend([[a0,b0,c0],[c0,d0,a0]])
    return tuple(np.asarray(a) for a in (vs,ns,fs,uv,joints,[[1.,0.,0.,0.]]*len(vs)))


def skeleton(g,rig):
    inv=[]
    def index(name):
        return list(rig.bones.keys()).index(name)
    for name,(parent,p) in rig.bones.items():
        local=p-rig.bones[parent][1] if parent else p
        d=dict(name=name,translation=(local*BUILD_SCALE).tolist())
        children=[index(k) for k,(par,_) in rig.bones.items() if par==name]
        if children:d['children']=children
        g.g['nodes'].append(d)
        m=np.eye(4)
        m[:3,3]=-p*BUILD_SCALE
        inv.append(m.T.ravel())
    g.g['skins']=[dict(name='FleshRig',skeleton=0,joints=list(range(len(inv))),inverseBindMatrices=g.accessor(inv))]
    g.g['scenes']=[dict(name='Crawler',nodes=[0,len(inv)])]
    g.g['nodes'].append(dict(name='Dermis',mesh=0,skin=0))


def main():
    data=np.load(TEMP/'body.npz')
    v,n,fl,l,uv=[data[k] for k in ['v','n','fl','l','uv']]
    faces=l[fl]
    rig=Rig()
    paint=Painter(v,faces,rig)
    j,w=paint.joints,paint.weights
    # Original duplicated UV vertices are split only after painting.
    # This guarantees identical positions and weights on both sides.
    pairs=np.column_stack([l,np.rint(uv*1.e6).astype(int)])
    _,idx,back=np.unique(pairs,axis=0,return_index=True,return_inverse=True)
    vertices=l[idx]
    fb=back.ravel()[fl]
    skin=v[vertices],n[vertices],fb,uv[idx],j[vertices],w[vertices]
    g=GLB()
    add_materials(g)
    skeleton(g,rig)
    color,flow=attributes(v,n,faces)
    primitives=[]
    for i,(p,no,tri,st,ids,wt) in enumerate((skin,eye_surface(rig),eye_surface(rig,True))):
        args=dict(POSITION=g.accessor(p*BUILD_SCALE,ispos=True),NORMAL=g.accessor(no),TEXCOORD_0=g.accessor(st),
                  JOINTS_0=g.accessor(ids,'H'),WEIGHTS_0=g.accessor(wt))
        if i==0:
            args.update(COLOR_0=g.accessor(color[vertices]),TEXCOORD_1=g.accessor(flow[vertices]))
        primitives.append(dict(attributes=args,indices=g.accessor(tri.ravel(),'I'),material=i,mode=4))
        print('Surface', i, 'vertices',len(p),'triangles',len(tri))
    g.g['meshes']=[dict(name='Crawler',primitives=primitives)]
    anatomy={'limbs':rig.limbs,'tets':[k for tet in rig.tets for k in tet],'soft':rig.soft,'pins':resolve(v,j,w,rig),'tips':digit_hulls(v,j,w,rig)}
    anatomy['shoulder']=skin_points(v,j,w,rig)
    anatomy['size']=BUILD_SCALE
    for pair in anatomy['pins']:
        for pin in pair:
            pin[0]=(np.asarray(pin[0])*BUILD_SCALE).round(7).tolist()
    g.save(OUT/'Crawler.glb')
    (OUT/'anatomy.json').write_text(json.dumps(anatomy,indent=1)+'\n')
    np.savez(TEMP/'w',j=j,w=w)
    print('Bones:',len(rig.bones),'Unweighted verts:',np.sum(w.sum(1)<.999),'Maximum error:',abs(w.sum(1)-1.).max())


if __name__=='__main__':main()
