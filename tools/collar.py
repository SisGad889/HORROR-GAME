"""Reduce changes of bone weights across short edges of the throat and shoulder folds."""
import numpy as np
from scipy.sparse import coo_matrix,diags


def relax(rest, faces, joints, weights, names, fade, iterations=147, hold=.0008, shoulders=False):
    # Work in the same precision and welded order as the exported skin.
    v,indices,inv=np.unique(rest.astype('f'),axis=0,return_index=True,return_inverse=True)
    f=inv.ravel()[faces]
    j,w=joints[indices],weights[indices]
    x,y,z=v.T
    mask=fade(.895,.632,np.abs(x))*fade(.134,.309,y)*fade(1.09,.808,y)*fade(.228,.647,z)*fade(1.232,1.091,z)
    if shoulders:
        # The web between the load-bearing arms changes from a soft
        # tetrahedron to three independently rotating shoulder roots.
        r=np.abs(x)
        mask=fade(.49,.705,r)*fade(1.54,1.343,r)*fade(.497,.845,y)*fade(1.791,1.363,y)*fade(-.503,-.125,z)*fade(.962,.498,z)
    # Keep teeth, tongue, cheeks and distal limb motion exactly as authored.
    fixed=np.array([k.startswith(('Tongue','Lip','Chin','Eye')) or (k.startswith('Tissue') and int(k[6:])>=91) or (k.startswith('A') and k[3:] not in ('0','1','Roll')) for k in names])
    mask[np.any(fixed[j] & (w>.00001),axis=1)]=0
    use=mask>.001
    tri=f[np.any(use[f],axis=1)]
    active,ix=np.unique(tri,return_inverse=True)
    tri=ix.reshape(-1,3)
    v,j,w,mask=v[active],j[active],w[active],mask[active,None].astype('f')
    bones,ix=np.unique(j,return_inverse=True)
    W=np.zeros((len(v),len(bones)),'f')
    np.add.at(W,(np.arange(len(v))[:,None],ix.reshape(-1,4)),w)
    fixed0=W.copy()
    rows=np.arange(len(v))[:,None]
    p,q=tri[:,[0,1,2]].ravel(),tri[:,[1,2,0]].ravel()
    length=np.linalg.norm(v[p]-v[q],axis=1)
    density=np.maximum(length,.002)**-1.6
    net=coo_matrix((density.astype('f'),(p,q)),shape=(len(v),len(v))).tocsr()
    net=net+net.T
    net=(diags(1/np.maximum(np.asarray(net.sum(1)).ravel(),.001))@net).tocsr()
    # Keep the significant articulations and redistribute weak samples
    # of the same elastic belly ring onto its strongest representatives.
    tissue=np.array([names[i].startswith('Tissue') and int(names[i][6:])<91 for i in bones])
    shell=np.array([names[i] in ('Skull','Jaw') for i in bones])
    scale=.84*mask
    alpha=hold*mask+1.-mask
    for _ in range(iterations):
        V=net@W
        V=V*(1-alpha)+fixed0*alpha
        V=W+(V-W)*scale
        chosen=V*(1.+shell[None,:]*mask*.78)
        keep=np.argpartition(chosen,-4,axis=1)[:,-4:]
        W.fill(0)
        W[rows,keep]=V[rows,keep]
        delta=(V[:,tissue]-W[:,tissue]).sum(1)
        survive=W[:,tissue].sum(1)
        W[:,tissue]*=(1.+delta/np.maximum(survive,.02))[:,None]
        W/=W.sum(1,keepdims=True)
    selected=np.where(mask[:,0]>.001)[0]
    W=W[selected]
    keep=np.argsort(-W,axis=1)[:,:4]
    targets=indices[active[selected]]
    joints[targets]=bones[keep]
    weights[targets]=W[np.arange(len(selected))[:,None],keep]
