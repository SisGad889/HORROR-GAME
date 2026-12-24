"""Look for brief limb flips in a dense simulation dump (one row per tick)."""
import argparse
from pathlib import Path
import numpy as np
from skin_audit import frames, CACHE
from anatomy import Rig, BUILD_SCALE

def analyze(path):
    names,roots,pose=frames(path)
    assert len(roots)>1000,'Run tests/dump_poses.gd with -- --test --dense'
    rig=Rig()
    pivots=np.array([rig.bones[name][1] for name in names])*BUILD_SCALE
    p=np.einsum('tijk,ij->tik',pose[:,:,:3],pivots)+pose[:,:,3]
    speed=np.linalg.norm(np.diff(p,axis=0),axis=-1)
    accel=np.linalg.norm(np.diff(p,axis=0,n=2),axis=-1)
    rotation=np.arccos(np.clip(((pose[1:,:,:3]*pose[:-1,:,:3]).sum((2,3))-1.)*.5,-1.,1.))*180/np.pi
    print('Maximum per tick at 60 Hz. Translation in mm, rotation in degrees.')
    for label,group in [('Body',lambda n: n.startswith(('Tissue','Skull','Spine'))),
                       ('Fingers',lambda n: n.startswith('A') and '_D' in n),
                       *[(f'Arm{i}',lambda n,i=i:n.startswith(f'A{i}_') and '_D' not in n) for i in range(6)]]:
        ids=np.array([group(n) for n in names])
        print(label,end=' ')
        for measure,units,first in [(speed,1000,2),(accel,1000,3),(rotation,1,2)]:
            selected=measure[:,ids]
            score=selected.max(1)*units
            row=score.argmax()
            key=selected[row].argmax()
            print('%4.1f/%5.1f %s @%d'%(np.percentile(score,98),score[row],np.array(names)[ids][key],row+first),end='  ')
        print()

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--poses', type=Path, default=CACHE/'poses.bin')
    analyze(parser.parse_args().poses)
