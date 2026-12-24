"""Surface masks, local shading of folds and a tile of capillary detail."""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
import igl.embree

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/creature'


def fade(a,b,x):
    t=np.clip((x-a)/(b-a),0.,1.)
    return t*t*(3.-2.*t)


def attributes(v,n,f):
    occ=igl.embree.ambient_occlusion(v,f.astype('int64'),v+.0016*n,n,192)
    print('Occlusion',np.quantile(occ,[.01,.5,.9,.99]))
    x,y,z=v.T
    width=abs(x-.066)
    deep=fade(.414,.289,width)*fade(.748,.94,y)*fade(1.386,1.205,y)*fade(.688,.971,z)
    inside=deep*fade(1.35,1.137,z+.86*width**2)
    wet=fade(.48,.295,width)*fade(1.51,1.29,y)*fade(.32,.54,y)*fade(.86,1.18,z)
    wet=np.maximum(wet,.64*fade(.33,.22,np.abs(width-.32))*fade(1.89,1.58,y)*fade(1.02,1.35,y)*fade(.91,1.13,z))
    color=np.stack((1.-occ,inside,wet),1)
    return color,np.stack((x,y),1)


def pores():
    import weathering as noise
    noise.N=1024
    m=noise.N
    x,y=np.meshgrid(np.arange(m,dtype='float32')/m,np.arange(m,dtype='float32')/m)
    rng=np.random.default_rng(8149)
    cloud=noise.fbm(7,6,.68)
    warp_x=noise.fbm(5,6,.54)
    warp_y=noise.fbm(6,5,.56)
    pattern=np.stack((x+.011*warp_x,y+.009*warp_y),-1)
    def cells(count,aspect):
        pts=rng.random((count,2))*[1.,aspect]
        dist,idx=cKDTree(pts,boxsize=[1.,aspect]).query(pattern%1*[1.,aspect],k=2,workers=4)
        return (dist[...,1]-dist[...,0]).astype('f')*(count/aspect)**.5
    macro=cells(245,1.31)
    cells_mid=cells(1310,.9)
    cells_fine=cells(20550,1.21)
    grain=noise.fbm(166,4,.85)
    salt=noise.fbm(27,5,.75)
    flow=noise.fbm(70,5,.7,.033)
    vein=np.exp(-macro*macro*94.)*fade(-.28,1.72,salt*.66+cloud)*.98
    web=np.exp(-cells_mid*cells_mid*39.)*fade(-1.9,1.04,salt*.47-cloud)
    crease=(1.-fade(.0,.30,cells_fine))**1.8
    dot=fade(1.22,2.78,salt-.2*grain)
    h=.072*cloud+.05*grain+.03*flow-.10*dot-.083*crease+.30*vein-.123*web+.055*salt
    h=noise.bump(np.array([.5,.5,1.],dtype='f')+np.zeros((*x.shape,1),dtype='f'),h,1.46)
    color=np.stack((noise.sat(web*.8+vein),noise.sat(.51+.12*grain+.095*cloud+.051*flow-.19*dot-.11*crease),noise.sat(vein*.95+flow*.084)),2)
    noise.save('Plexus',color,OUT)
    noise.save('Follicles',h,OUT)


if __name__=='__main__':
    pores()
