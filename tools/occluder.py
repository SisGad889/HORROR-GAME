"""Generate a welded shadow caster using the *same* skin bind indices."""
from pathlib import Path
import numpy as np
from scipy.spatial import cKDTree
import fast_simplification as fs
import igl
from anatomy import BUILD_SCALE

root=Path(__file__).resolve().parents[1]
src=root/'.work'
data=np.load(src/'body.npz')
v=data['v'].copy()
tri=data['l'][data['fl']]
j,w=np.load(src/'w.npz').values()
p,f=fs.simplify(v.copy(),tri.copy(),target_count=43400,agg=5.1)
a,b,c=p[f].transpose(1,0,2)
f=f[np.linalg.norm(np.cross(b-a,c-a),axis=1)>1.e-10]
ids,remap=np.unique(f,return_inverse=True)
p=p[ids]
f=remap.reshape(-1,3)
n=igl.per_vertex_normals(p,f)
invalid=~np.isfinite(n).all(axis=1) | (np.linalg.norm(n,axis=1)<.01)
n[invalid]=data["n"][cKDTree(v).query(p[invalid])[1]]
n/=np.linalg.norm(n,axis=1,keepdims=True)
assert np.isfinite(n).all() and np.isfinite(p).all()
# Opaque silhouette only. Interpolate the four largest weights in the
# closest surface triangle to avoid splitting the finger edges.
_,face,nearest=igl.point_mesh_squared_distance(p,v,tri.astype('int64'))
support=tri[face]
ba=igl.barycentric_coordinates(nearest,*[v[k] for k in support.T])
influences=(ba[:,:,None]*w[support]).reshape(len(p),12)
bones=j[support].reshape(len(p),12)
weights=np.zeros((len(p),315),'f')
np.add.at(weights,(np.arange(len(p))[:,None],bones),influences)
idx=np.argpartition(weights,-4,axis=1)[:,-4:]
normalized=np.take_along_axis(weights,idx,axis=1).clip(0,1)
normalized/=normalized.sum(1,keepdims=True)
assert np.isfinite(normalized).all()
with (src/'occluder.bin').open('wb') as stream:
    for array,dtype in [(p*BUILD_SCALE,'f'),(n,'f'),(idx,'i'),(normalized,'f'),(f[:,::-1],'i')]:
        block=array.astype(dtype).tobytes()
        stream.write(len(block).to_bytes(4,'little'))
        stream.write(block)
print('Occluder:',len(f),'triangles',len(p),'vertices')
