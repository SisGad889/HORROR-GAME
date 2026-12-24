"""Fit the supplied USP and Python to the existing Gallery sidearm poses.

Run with Python 3 and NumPy. The output is a pair of intermediate GLBs retaining
the original 21-joint Carpus hand plus five untouched, externally referenced maps.
"""
from pathlib import Path
from base64 import b64decode
from urllib.parse import unquote
import argparse
import copy
import io
import json
import struct
import tempfile
import zipfile
import numpy as np


def apply(matrix, points):
    return np.asarray(points) @ matrix[:3, :3].T + matrix[:3, 3]


def local(node):
    if 'matrix' in node:
        return np.array(node['matrix'], float).reshape(4, 4).T
    mat = np.eye(4)
    x, y, z, w = node.get('rotation', [0, 0, 0, 1])
    cross = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    mat[:3, :3] = (np.eye(3) + 2 * (w * cross + cross @ cross)) * node.get('scale', [1]*3)
    mat[:3, 3] = node.get('translation', [0]*3)
    return mat


class Scene:
    def __init__(self, path):
        path = Path(path).resolve()
        src = path.read_bytes()
        binary = None
        if src[:4] == b'glTF':
            version, length = struct.unpack_from('<II', src, 4)
            if version != 2 or length != len(src):
                raise ValueError('Expected a complete GLB 2.0 file')
            jsize, jtype = struct.unpack_from('<I4s', src, 12)
            if jtype != b'JSON':
                raise ValueError('First GLB chunk is not JSON')
            self.doc = json.loads(src[20:20+jsize])
            if 20+jsize < length:
                bsize, btype = struct.unpack_from('<I4s', src, 20+jsize)
                if btype == b'BIN\0':
                    binary = memoryview(src)[28+jsize:28+jsize+bsize]
        else:
            self.doc = json.loads(src)
        self.buffers = []
        for buf in self.doc['buffers']:
            uri = buf.get('uri')
            if uri is None:
                data = binary
            elif uri.startswith('data:') and ';base64,' in uri:
                data = b64decode(uri.split(',', 1)[1], validate=True)
            else:
                sibling = (path.parent / unquote(uri)).resolve()
                if ':' in uri or not sibling.is_relative_to(path.parent):
                    raise ValueError('Only local buffers under the supplied folder are supported')
                data = sibling.read_bytes()
            if data is None or len(data) < buf['byteLength']:
                raise ValueError('Missing or truncated glTF buffer')
            self.buffers.append(data)
        self.nodes = self.doc['nodes']
        self.roots = self.doc['scenes'][self.doc.get('scene', 0)]['nodes']
        self.world = self.pose({})
        self.primitives = {}
        for i in self.world:
            n = self.nodes[i]
            if 'mesh' in n:
                for j, p in enumerate(self.doc['meshes'][n['mesh']]['primitives']):
                    self.primitives[f'{i}.{j}'] = (i, p)

    def pose(self, rotations):
        result = {}

        def visit(i, parent):
            if i in result:
                raise ValueError('Scene hierarchy is not a tree')
            node = self.nodes[i]
            mat = parent @ local(node)
            if node.get('name') in rotations:
                mat = mat @ rotations[node['name']]
            result[i] = mat
            for c in node.get('children', []):
                visit(c, mat)

        for root in self.roots:
            visit(root, np.eye(4))
        return result

    def accessor(self, i):
        a = self.doc['accessors'][i]
        if 'sparse' in a or 'bufferView' not in a:
            raise ValueError('Need ordinary, uncompressed glTF accessors')
        v = self.doc['bufferViews'][a['bufferView']]
        if 'EXT_meshopt_compression' in v.get('extensions', {}):
            raise ValueError('Need uncompressed glTF, found meshopt extension')
        dtype = np.dtype({5120:'i1', 5121:'u1', 5122:'<i2', 5123:'<u2',
                          5125:'<u4', 5126:'<f4'}[a['componentType']])
        cols = {'SCALAR':1, 'VEC2':2, 'VEC3':3, 'VEC4':4, 'MAT4':16}[a['type']]
        offset = a.get('byteOffset', 0) + v.get('byteOffset', 0)
        arr = np.ndarray((a['count'], cols), dtype=dtype, buffer=self.buffers[v['buffer']],
                         offset=offset, strides=(v.get('byteStride', dtype.itemsize*cols), dtype.itemsize))
        if a.get('normalized', False):
            return np.maximum(arr.astype(float)/np.iinfo(dtype).max, -1.)
        return arr

    def by_name(self, name):
        return [k for k, (i, _) in self.primitives.items() if self.nodes[i].get('name') == name]

    def vertices(self, key, pose=None):
        i, p = self.primitives[key]
        if 'KHR_draco_mesh_compression' in p.get('extensions', {}):
            raise ValueError('Need uncompressed glTF, found Draco extension')
        n = self.nodes[i]
        attrs = p['attributes']
        v = self.accessor(attrs['POSITION']).astype(float)
        weights = n.get('weights', self.doc['meshes'][n['mesh']].get('weights', []))
        for w, target in zip(weights, p.get('targets', [])):
            if w and 'POSITION' in target:
                v += self.accessor(target['POSITION']) * w
        world = self.world if pose is None else pose
        if 'skin' not in n:
            return apply(world[i], v)
        skin = self.doc['skins'][n['skin']]
        bones = np.array([world[j] for j in skin['joints']])
        if 'inverseBindMatrices' in skin:
            bones = bones @ self.accessor(skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
        result = np.zeros_like(v)
        k = 0
        while f'JOINTS_{k}' in attrs:
            ids = self.accessor(attrs[f'JOINTS_{k}'])
            weight = self.accessor(attrs[f'WEIGHTS_{k}'])
            for col in range(ids.shape[1]):
                b = bones[ids[:, col]]
                result += weight[:, col, None] * (np.einsum('ijk,ik->ij', b[:,:3,:3], v) + b[:,:3,3])
            k += 1
        if not k:
            raise ValueError('Skin has no joint attributes')
        return result

    def triangles(self, key, pose=None):
        v = self.vertices(key, pose)
        _, p = self.primitives[key]
        if p.get('mode',4) != 4:
            raise ValueError(f'{key} is not a triangle list')
        indices = self.accessor(p['indices']) if 'indices' in p else np.arange(len(v))
        return v[indices.reshape(-1,3)]


def extract(archives, dest):
    for name in ['Pistol','Revolver']:
        root = dest/name
        root.mkdir(parents=True,exist_ok=True)
        if name=='Pistol':
            with zipfile.ZipFile(archives/'hk_usp_9mm_pistol.zip') as archive:
                for key in ['scene.gltf','scene.bin','license.txt','textures/USP9_baseColor.png',
                            'textures/USP9_normal.png','textures/USP9_metallicRoughness.png']:
                    path = root/key
                    path.parent.mkdir(parents=True,exist_ok=True)
                    path.write_bytes(archive.read(key))
        else:
            with zipfile.ZipFile(archives/'hd-revolver.zip') as archive:
                with zipfile.ZipFile(io.BytesIO(archive.read('source/4.zip'))) as inner:
                    for key in ['4.gltf','4.bin','python_n.png','python_d.png']:
                        (root/key).write_bytes(inner.read(key))


ROOT = next((p for p in Path(__file__).resolve().parents if (p/'combat/models').exists()), Path.cwd())
RX = np.diag([-1.,1.,-1.])  # Both source scenes look along +Z
USP_SCALE = 1.
USP_Y, USP_Z = 0.,21.50
USP_BORE = 67.01732
REV_BORE, REV_AXLE = 3.280905, 2.71587
REV_SCALE = 13.43/(REV_BORE-REV_AXLE)
REV_Y, REV_Z = 22.,17.50
REV_TRIGGER = -.280
ROLES = ['Frame','Trigger','Hammer']
GROUPS = {'Pistol':ROLES+['Magazine','Slide'],
          'Revolver':ROLES+['Crane','Cylinder','Extractor','Latch']+[f'Round{i}' for i in range(6)]}


def rigid_islands(vertices, faces):
    # Join split UV seams by position only for finding connected pieces.
    _, ids = np.unique(np.round(vertices,4),axis=0,return_inverse=True)
    ids = ids.ravel()
    parent = list(range(int(ids.max())+1))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for a,b,c in ids[faces].tolist():
        a,b,c = root(a),root(b),root(c)
        parent[a] = parent[b] = parent[c] = min(a,b,c)
    mapping = np.unique([root(i) for i in range(len(parent))],return_inverse=True)[1]
    return mapping[ids[faces[:,0]]]


def rotation_x(angle):
    c,s = np.cos(angle),np.sin(angle)
    return np.array([[1.,0.,0.],[0.,c,-s],[0.,s,c]])


def positions(label,raw):
    raw = np.asarray(raw)
    if label=='Pistol':
        return (raw-[0.,USP_BORE,0.]) @ RX * USP_SCALE + [0.,USP_Y,USP_Z]
    return (raw-[0.,REV_BORE,0.]) @ RX * REV_SCALE + [0.,REV_Y,REV_Z]


def mark_usp(raw,faces):
    islands = rigid_islands(raw,faces)
    # This file uses a single glTF primitive. Both sights are rigid with the slide.
    names = np.array(['Frame','Slide','Frame','Magazine','Frame','Frame','Trigger',
                      'Slide','Slide','Hammer','Frame','Frame','Frame'])
    if np.bincount(islands).tolist()!=[24,1534,2311,446,24,260,420,80,64,474,194,24,226]:
        raise ValueError('The supplied USP differs from the measured source')
    roles = names[islands]
    # The barrel and breech share a rim and some chamber vertices with the upper slide.
    # The wall rings belong with the fixed barrel so the ejection port opens on cycling.
    radial = np.linalg.norm(raw[:,:2]-[0.,USP_BORE],axis=1)
    depth = raw[:,2]
    tube = ((radial<7.68) & (depth>154.48)) | np.isclose(depth,43.7123) | np.isclose(depth,82.0917)
    tube |= (depth>54.18)&(depth<54.25)
    barrel = (roles=='Slide') & tube[faces].all(1)
    if barrel.sum()!=240:
        raise ValueError('USP barrel boundary changed')
    roles[barrel]='Frame'
    return roles


def mark_revolver(scene,i,attrs,faces):
    bones = scene.doc['skins'][scene.nodes[i]['skin']]['joints']
    weights,ids = attrs['WEIGHTS_0'],attrs['JOINTS_0']
    bone = np.asarray(bones)[ids[np.arange(len(ids)),weights.argmax(1)]]
    if np.min(weights.max(1))<.99999 or np.any(bone[faces]!=bone[faces[:,0,None]]):
        raise ValueError('The Python source is no longer rigidly weighted')
    names = {'357.base':'Frame','357.drum':'Cylinder','357.extractor':'Extractor',
             '357.crane':'Crane','357.drumrelease':'Latch','357.hammer':'Hammer','357.trigger':'Trigger'}
    for j in range(6):
        names[f'357.bullets_{j+1}'] = f'Round{(-j)%6}'
    return np.array([names[scene.nodes[j]['name']] for j in bone[faces[:,0]]])


def partition(scene,label):
    groups = {name:[] for name in GROUPS[label]}
    total = 0
    for key,(i,p) in scene.primitives.items():
        attrs = {k:scene.accessor(a) for k,a in p['attributes'].items()}
        f = scene.accessor(p['indices']).reshape(-1,3)
        total += len(f)
        if label=='Pistol':
            raw = scene.vertices(key)*1000.
            roles = mark_usp(raw,f)
            # Original FBX root does a scale by .01 and cancels its own two rotations.
            np.testing.assert_allclose(scene.world[i][:3,:3],np.eye(3)*.01,atol=1.e-8)
        else:
            # At the authored rest pose the global joint transforms cancel inverse binds.
            # Keep raw positions and matched normals, avoiding roundoff across shared seams.
            raw = attrs['POSITION'].astype(float)
            np.testing.assert_allclose(scene.vertices(key),raw,atol=1.e-6)
            roles = mark_revolver(scene,i,attrs,f)
        xyz = positions(label,raw)
        for role in np.unique(roles):
            ids,indices = np.unique(f[roles==role],return_inverse=True)
            pos = xyz[ids].copy()
            rot = RX
            if label=='Revolver' and role=='Trigger':
                pin = positions(label,scene.world[51][:3,3])
                r = rotation_x(REV_TRIGGER)
                pos = (pos-pin)@r.T+pin
                rot = r@rot
            if role.startswith('Round'):
                a = int(role[5:])*np.pi/3.
                center = (pos.max(0)+pos.min(0))*.5
                goal = np.array([np.sin(a),np.cos(a)-1])*13.43+[0.,REV_Y]
                delta = goal-center[:2]
                if np.linalg.norm(delta)>.25:
                    raise ValueError('Source chamber index changed')
                pos[:,:2] += delta
            blocks = {'POSITION':pos*.001, 'NORMAL':attrs['NORMAL'][ids]@rot.T,
                      'TEXCOORD_0':attrs['TEXCOORD_0'][ids]}
            if 'TANGENT' in attrs:
                t = attrs['TANGENT'][ids]
                blocks['TANGENT'] = np.c_[t[:,:3]@rot.T,t[:,3]]
            groups[role].append((blocks,indices.reshape(-1,3)))
    output = {}
    for name,batches in groups.items():
        if not batches:
            raise ValueError(f'No faces for {label}/{name}')
        attrs = {k:np.vstack([b[k] for b,_ in batches]) for k in batches[0][0]}
        offsets = np.cumsum([0]+[len(b['POSITION']) for b,_ in batches[:-1]])
        faces = np.vstack([f+n for (_,f),n in zip(batches,offsets)])
        output[name] = attrs,faces
    if sum(len(f) for _,f in output.values()) != total:
        raise ValueError('A source triangle was duplicated or lost')
    return output


class Package:
    def __init__(self,label):
        self.binary = bytearray()
        self.g = dict(asset=dict(version='2.0',generator='Gallery sidearm conversion'),
            bufferViews=[],accessors=[],meshes=[],nodes=[],materials=[],skins=[],
            scenes=[dict(name=label,nodes=[])],scene=0)

    def accessor(self,data,kind=5126,position=False):
        values = np.asarray(data,dtype={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[kind])
        values = np.ascontiguousarray(values)
        if not np.isfinite(values).all():
            raise ValueError('Non-finite attribute in viewmodel')
        self.binary.extend(b'\0'*(-len(self.binary)%4))
        views = self.g['bufferViews']
        views.append(dict(buffer=0,byteOffset=len(self.binary),byteLength=values.nbytes))
        self.binary.extend(values.tobytes())
        width = 1 if values.ndim==1 else values.shape[1]
        typ = {1:'SCALAR',2:'VEC2',3:'VEC3',4:'VEC4',16:'MAT4'}[width]
        a = dict(type=typ,bufferView=len(views)-1,componentType=kind,count=len(values))
        if position:
            a.update(min=values.min(0).tolist(),max=values.max(0).tolist())
        self.g['accessors'].append(a)
        return len(self.g['accessors'])-1

    def add_mesh(self,name,attrs,indices,material,skin=None):
        if indices.min()<0 or indices.max()>=len(attrs['POSITION']):
            raise ValueError(f'Invalid index on {name}')
        stored = {k:self.accessor(v,5123 if k.startswith('JOINTS') else 5126,k=='POSITION')
                  for k,v in attrs.items()}
        prim = dict(attributes=stored,indices=self.accessor(indices.ravel(),5125),material=material,mode=4)
        g = self.g
        node = dict(name=name,mesh=len(g['meshes']))
        if skin is not None:
            node['skin'] = skin
        g['meshes'].append(dict(name=name,primitives=[prim]))
        g['scenes'][0]['nodes'].append(len(g['nodes']))
        g['nodes'].append(node)

    def setup_hand(self,hand):
        g = self.g
        skin = copy.deepcopy(hand.doc['skins'][0])
        if skin['joints']!=list(range(21)) or hand.nodes[0]['name']!='Carpus':
            raise ValueError('Expected the Gallery 21-joint Carpus hand')
        g['nodes'] = copy.deepcopy(hand.nodes[:21])
        skin['inverseBindMatrices'] = self.accessor(hand.accessor(skin['inverseBindMatrices']))
        g['skins'] = [skin]
        g['scenes'][0]['nodes'].append(0)
        g['materials'] = [dict(name='Finish',pbrMetallicRoughness=dict(roughnessFactor=.45,
                                                                       metallicFactor=.55),doubleSided=True)]

    def add_hand(self,hand):
        for name in ('Hand','Finger'):
            if len(hand.by_name(name))!=1:
                raise ValueError('--originals must refer to the original Gallery GLBs with Hand and Finger meshes')
            key, = hand.by_name(name)
            i,p = hand.primitives[key]
            if hand.nodes[i].get('skin')!=0:
                raise ValueError(f'Expected a skinned {name} surface')
            attrs = {k:hand.accessor(a) for k,a in p['attributes'].items()}
            self.add_mesh(name,attrs,hand.accessor(p['indices']),0,0)

    def add_maps(self,label,scene,source,output):
        g = self.g
        if label=='Pistol':
            g['asset']['extras'] = copy.deepcopy(scene.doc['asset']['extras'])
            files = ['textures/USP9_baseColor.png','textures/USP9_metallicRoughness.png',
                     'textures/USP9_normal.png']
            material = copy.deepcopy(scene.doc['materials'][0])
        else:
            g['asset']['extras'] = dict(title='[HD] REVOLVER',author='TerMaty',
                source='https://sketchfab.com/3d-models/hd-revolver-f98c4433d50344cc92c482e338a1fd11',
                license='Free Standard (https://sketchfab.com/licenses)')
            files = ['python_d.png','python_n.png']
            material = dict(name='Python',doubleSided=True,normalTexture={'index':1},
                            pbrMetallicRoughness=dict(baseColorTexture={'index':0},metallicFactor=.0,
                                                      roughnessFactor=.5))
        g['materials'].append(material)
        g['images'] = []
        g['textures'] = []
        g['samplers'] = [dict(magFilter=9729,minFilter=9987,wrapS=10497,wrapT=10497)]
        for idx,key in enumerate(files):
            uri = 'textures/'+Path(key).name
            destination = output/uri
            destination.parent.mkdir(exist_ok=True,parents=True)
            destination.write_bytes((source/key).read_bytes())
            g['images'].append(dict(name=Path(key).stem,uri=uri))
            g['textures'].append(dict(sampler=0,source=idx))

    def save(self,path):
        self.binary.extend(b'\0'*(-len(self.binary)%4))
        self.g['buffers'] = [dict(byteLength=len(self.binary))]
        data = json.dumps(self.g,separators=(',',':'),allow_nan=False).encode()
        data += b' '*(-len(data)%4)
        with path.open('wb') as out:
            out.write(struct.pack('<4sIII4s',b'glTF',2,28+len(data)+len(self.binary),len(data),b'JSON'))
            out.write(data)
            out.write(struct.pack('<I4s',len(self.binary),b'BIN\0'))
            out.write(self.binary)


def audit(path,label,source,hand,groups):
    """Read the actual serialized GLB and check source conservation, normals, rig and UV layouts."""
    scene = Scene(path)
    if set(scene.by_name('Hand')+scene.by_name('Finger')) != {
        k for k,(i,p) in scene.primitives.items() if 'skin' in scene.nodes[i]
    }:
        raise ValueError(f'Unexpected skin layout on {label}')
    if scene.nodes[:21]!=hand.nodes[:21]:
        raise ValueError('The hand rest pose changed')
    np.testing.assert_array_equal(
        scene.accessor(scene.doc['skins'][0]['inverseBindMatrices']),
        hand.accessor(hand.doc['skins'][0]['inverseBindMatrices']))
    for name in ['Hand','Finger']:
        _,p = scene.primitives[scene.by_name(name)[0]]
        _,ref = hand.primitives[hand.by_name(name)[0]]
        for k,a in ref['attributes'].items():
            np.testing.assert_array_equal(scene.accessor(p['attributes'][k]),hand.accessor(a))
        np.testing.assert_array_equal(scene.accessor(p['indices']),hand.accessor(ref['indices']))
    total = 0
    for role,(attrs,faces) in groups.items():
        key, = scene.by_name(role)
        i,p = scene.primitives[key]
        if i not in scene.roots or p['material']!=1:
            raise ValueError(f'{role} must be a textured scene root')
        np.testing.assert_array_equal(scene.world[i],np.eye(4))
        np.testing.assert_array_equal(scene.accessor(p['indices']).reshape(-1,3),faces)
        for k,v in attrs.items():
            np.testing.assert_array_equal(scene.accessor(p['attributes'][k]),v.astype('<f4'))
        a,b,c = scene.triangles(key).transpose(1,0,2)
        normals = scene.accessor(p['attributes']['NORMAL'])
        np.testing.assert_allclose(np.linalg.norm(normals,axis=1),1.,atol=.00001)
        if np.any(np.sum(np.cross(b-a,c-a)*normals[faces].mean(1),axis=1)<=0):
            raise ValueError(f'Winding or degenerate face on {role}')
        total += len(faces)
    if total!=dict(Pistol=6081,Revolver=44491)[label]:
        raise ValueError('Source triangle count changed')
    for img in scene.doc['images']:
        original = source/(img['uri'] if label=='Pistol' else Path(img['uri']).name)
        if (path.parent/img['uri']).read_bytes()!=original.read_bytes():
            raise ValueError(f"Texture changed: {img['uri']}")


def convert(label,source,hand_dir,output):
    filepath = source/('scene.gltf' if label=='Pistol' else '4.gltf')
    scene = Scene(filepath)
    hand = Scene(hand_dir/(label+'.glb'))
    groups = partition(scene,label)
    package = Package(label)
    package.setup_hand(hand)
    package.add_maps(label,scene,source,output)
    for name,(attrs,faces) in groups.items():
        package.add_mesh(name,attrs,faces,1)
    package.add_hand(hand)
    path = output/(label+'.glb')
    package.save(path)
    audit(path,label,source,hand,groups)
    print(label,sum(len(f) for _,f in groups.values()),'source triangles',
          {k:len(f) for k,(_,f) in groups.items()})
    return groups


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--archives',type=Path,default=Path.home()/'Downloads')
    refs = ROOT/'.work/models/original'
    parser.add_argument('--originals','--hands',dest='hands',type=Path,
                        default=refs if (refs/'Pistol.glb').is_file() else ROOT/'combat/models')
    parser.add_argument('--out',type=Path,default=ROOT/'.work/models/guns/out')
    args = parser.parse_args()
    if args.hands.resolve()==args.out.resolve():
        parser.error('Choose an output directory distinct from the original rig files')
    args.out.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(dir=args.out) as temp:
        extract(args.archives,Path(temp))
        for label in GROUPS:
            convert(label,Path(temp)/label,args.hands,args.out)


if __name__=='__main__':
    main()
