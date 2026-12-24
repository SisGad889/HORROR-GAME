"""Surface attachments where the broad shoulder blends into the upper arm."""
import json
from pathlib import Path
import numpy as np
from anatomy import Rig, BUILD_SCALE


def skin_points(v, j, w, rig):
    result=[]
    labels=list(rig.bones)
    tissue0=labels.index('Tissue0')
    compliant=(j>=tissue0)&(j<tissue0+91)
    mobility=(compliant*w).sum(1)
    y,z=v[:,1:].T
    for side in (-1,1):
        x=v[:,0]*side
        patch=(x>1.034)&(y>.285)&(y<1.24)&(z>-.465)&(z<.38)&(mobility>.313)
        anchors=set()
        # The local support point can change as the joint turns. Keep both
        # the outermost points and the ones most coupled to the humerus.
        for bottom in np.arange(.285,1.24,.148):
            for back in np.arange(-.465,.38,.157):
                ids=np.flatnonzero(patch&(y>=bottom)&(y<bottom+.148)&(z>=back)&(z<back+.157))
                if not len(ids):continue
                arm=1.-mobility[ids]
                for alpha in (0.,.157,.341):
                    anchors.add(int(ids[np.argmax(x[ids]+alpha*arm)]))
        crease=patch&(y>.788)&(y<1.11)&(abs(z)<.161)
        for bottom in np.arange(.79,1.1,.07):
            for back in np.arange(-.16,.16,.07):
                ids=np.flatnonzero(crease&(y>=bottom)&(y<bottom+.07)&(z>=back)&(z<back+.07))
                if len(ids):
                    anchors.add(int(ids[np.argmax(x[ids]-.64*mobility[ids])]))
        # Include the weighted underside that rotates below the rolled
        # shoulder. A centre particle alone misses the lateral overhang.
        base=(x>.634)&(x<1.267)&(y<.218)&(abs(z)<.86)&(mobility>.417)
        for bottom in np.arange(.637,1.24,.15):
            for back in np.arange(-.838,.856,.195):
                ids=np.flatnonzero(base&(x>=bottom)&(x<bottom+.15)&(z>=back)&(z<back+.195))
                if len(ids):
                    for influence in (.066,.218,.44):
                        anchors.add(int(ids[np.argmin(y[ids]-influence*(1.-mobility[ids]))]))
        for index in sorted(anchors):
            result.append([(v[index]*BUILD_SCALE).round(6).tolist(),[labels[i] for i in j[index]],w[index].round(7).tolist()])
    return result


if __name__=='__main__':
    root=Path(__file__).resolve().parents[1]
    path=root/'assets/creature/anatomy.json'
    data=json.loads(path.read_text())
    w=np.load(root/'.work/w.npz')
    data['shoulder']=skin_points(np.load(root/'.work/body.npz')['v'],w['j'],w['w'],Rig())
    print(len(data['shoulder']),'attachments')
    path.write_text(json.dumps(data,indent=1)+'\n')
