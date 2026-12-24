"""Segment crowns on the welded skin, retaining the original gum boundary.
Run after prepare_mesh.py. Measurements below are in the neutral scan frame.
The export is keyed by triangle centres so importer vertex sorting and UV
splits do not change tooth identity.
"""
from pathlib import Path
import json
import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra,connected_components
from anatomy import BUILD_SCALE

ROOT=Path(__file__).resolve().parents[1]
UPPER=[
 (-.196,1.071,1.174),(-.162,1.091,1.205),(-.123,1.114,1.262),
 (-.080,1.155,1.313),(-.049,1.179,1.366),(.000,1.215,1.408),
 (.042,1.235,1.433),(.095,1.234,1.437),(.140,1.238,1.417),
 (.186,1.229,1.376),(.231,1.218,1.334),(.242,1.202,1.289),
 (.263,1.173,1.257),(.287,1.156,1.217),(.327,1.144,1.163),
 (.351,1.12,1.118),(.364,1.098,1.081)]
LOWER=[
 (-.222,1.044,1.142),(-.189,.999,1.165),(-.154,.986,1.224),
 (-.106,.989,1.289),(-.058,.981,1.343),(.007,.988,1.369),
 (.082,.954,1.393),(.151,.949,1.373),(.211,.970,1.345),
 (.263,1.008,1.305),(.301,1.014,1.239),(.336,1.022,1.181),
 (.362,1.023,1.096)]
INNER=[(-.148,.887,1.262),(-.108,.887,1.324),(.027,.891,1.408),
       (.278,.919,1.327),(.321,.931,1.235)]


def segment():
    mesh=np.load(ROOT/'.work/body.npz')
    vertices=mesh['v']
    faces=mesh['l'][mesh['fl']]
    v=vertices[faces].mean(1)
    x,y,z=v.T
    area=(np.abs(x-.075)<.41)&(np.abs(y-1.09-.091*(x-.075))<.315)&(z>.916)
    f=faces[area]
    p=v[area]
    tex=np.asarray(Image.open(ROOT/'assets/creature/Crawler_CrawlerSkin.jpg').convert('RGB'))
    uv=mesh['uv'][mesh['fl'][area]].mean(1).clip(0,1)
    rgb=tex[(uv[:,1]*(tex.shape[0]-1)).astype(int),(uv[:,0]*(tex.shape[1]-1)).astype(int)].astype(float)
    # A crossing between crowns must travel through the gum. Use shared
    # edges, never world distance, so opposing fangs cannot get merged.
    edges=np.sort(f[:,[[0,1],[1,2],[2,0]]].reshape(-1,2),1)
    keys=edges[:,0].astype(np.int64)*len(vertices)+edges[:,1]
    order=np.argsort(keys)
    pair=np.diff(keys[order])==0
    a,b=order[:-1][pair]//3,order[1:][pair]//3
    enamel=np.clip((rgb[:,1]-74.)/44.,0.,1.)*np.clip((rgb[:,1]-rgb[:,0]*.37)/31.,0.,1.)
    span=np.linalg.norm(p[a]-p[b],axis=1)
    cost=span*(1.+3.6*(1.-.5*(enamel[a]+enamel[b]))**2)
    net=coo_matrix((cost,(a,b)),shape=(len(p),len(p))).tocsr()
    net=net+net.T
    marks=np.array(UPPER+LOWER+INNER)
    starts=np.array([np.argmin(np.linalg.norm(p-c,axis=1)+.022*(1.-enamel)) for c in marks])
    scores=dijkstra(net,indices=starts,limit=.134)
    # A broad enamel body can have a narrow, darker root. Grow it only
    # along the tooth axis and stop below the gum line.
    for i,c in enumerate(marks):
        q=p-c
        limit=.061 if i<len(UPPER)+len(LOWER) else .043
        scores[i]+=np.maximum(0.,np.linalg.norm(q[:,[0,2]],axis=1)-.023)*2.09
        scores[i]+=np.maximum(0.,abs(q[:,1])-limit)*5.
    which=scores.argmin(0)
    which[scores.min(0)>.061+.045*enamel]=-1
    # Close isolated triangles within a crown. Keep a single connected
    # component and one stable origin per ejected fragment.
    links=net.copy()
    links.data[:]=1
    for _ in range(2):
        for i in range(len(marks)):
            touch=links@(which==i)
            which[(touch>=2)&(which<0)]=i
    result=[]
    for i,c in enumerate(marks):
        chosen=np.flatnonzero(which==i)
        n,labels=connected_components(net[chosen][:,chosen],directed=False)
        if n>1:chosen=chosen[labels==labels[np.argmin(np.linalg.norm(p[chosen]-c,axis=1))]]
        assert len(chosen)>11,(i,len(chosen))
        centre=p[chosen].mean(0)
        result.append(dict(jaw='upper' if i<len(UPPER) else 'lower',
                           center=(centre*BUILD_SCALE).round(7).tolist(),
                           triangles=np.rint(p[chosen]*BUILD_SCALE*1.e5).astype(int).ravel().tolist()))
    return result


if __name__=='__main__':
    data=segment()
    out=ROOT/'combat/geometry/Enamel.json'
    out.parent.mkdir(exist_ok=True,parents=True)
    out.write_text(json.dumps(data,separators=(',',':'))+'\n')
    print(len(data),'independent crowns',sum(len(t['triangles'])//3 for t in data),'triangles')
