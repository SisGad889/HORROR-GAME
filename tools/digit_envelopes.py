"""Small convex support maps around each end phalanx, in bind coordinates."""
from pathlib import Path
import numpy as np
from anatomy import BUILD_SCALE, digits, Rig
import json


def build(v,j,w,rig):
    labels=list(rig.bones.keys())
    directions=np.asarray([[a,b,c] for a in range(-1,2) for b in range(-1,2) for c in range(-1,2) if a or b or c])
    hulls=[]
    for arm in range(6):
        result=[]
        for i,chain in enumerate(digits(arm)):
            ix=labels.index('A%d_D%d_%d'%(arm,i,len(chain)-1))
            delta=v[(j[:,0]==ix)&(w[:,0]>.46)]-chain[-1]
            assert len(delta)>2,(arm,i,len(delta))
            cloud=delta[np.unique(np.argmax(delta@directions.T,axis=0))]
            result.append((cloud*BUILD_SCALE).round(5).ravel().tolist())
        hulls.append(result)
    return hulls


if __name__=='__main__':
    root=Path(__file__).resolve().parents[1]
    f=root/'assets/creature/anatomy.json'
    data=json.loads(f.read_text())
    w=np.load(root/'.work/w.npz')
    data['tips']=build(np.load(root/'.work/body.npz')['v'],w['j'],w['w'],Rig())
    f.write_text(json.dumps(data,indent=1)+'\n')
