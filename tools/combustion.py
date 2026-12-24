"""Precompute an advected smoke column and a tileable gas field for Godot.
Run from the root with numpy, scipy and Pillow. No source footage/textures.
"""
import numpy as np
from scipy import ndimage as ndi
from scipy.fft import fftfreq, fft2, ifft2
from PIL import Image
from pathlib import Path

OUT=Path(__file__).resolve().parents[1]/"combat/effects"
OUT.mkdir(exist_ok=True,parents=True)
rng=np.random.default_rng(515871)


def field(n,sizes,persistence=.63):
    y,x=np.mgrid[:n,:n].astype('f')/n
    track=np.zeros_like(x)
    for k,i in enumerate(sizes):
        patch=rng.standard_normal((i,i)).astype('f')
        track+=ndi.map_coordinates(patch,(y*i,x*i),order=3,mode="grid-wrap")*persistence**k
    return (track-track.mean())/track.std()


def emit(name,data):
    pix=np.clip(np.round(data*255.),0.,255.).astype('uint8')
    Image.fromarray(pix).save(OUT/(name+".png"))


def gas():
    n=512
    a=field(n,[5,9,16,32,64,128,256],.741)
    b=field(n,[6,13,28,57,125,251],.676)
    c=field(n,[17,34,65,123,246],.846)
    emit("Gas",.5+.191*np.stack([a,b,c],axis=-1))


def curl():
    # Optical mass and local depth from one non-divergent slice. The
    # renderer resamples it at the velocities of individual fragments.
    n=256
    y,x=np.mgrid[:n,:n].astype('f')
    px=x-n*.50
    py=y-n*.61
    def gaussian(u,v,r):
        return np.exp(-((px-u)**2+(py-v)**2)/(r*r))
    def grad(q):return np.gradient(q,axis=1),np.gradient(q,axis=0)
    def advect(q,u,v):return ndi.map_coordinates(q,(y-v,x-u),order=1,mode="grid-wrap")
    def bfecc(q,u,v):
        # A local monotone limiter prevents halos at sharp density fronts.
        prediction=advect(q,u,v)
        reverse=advect(prediction,-u,-v)
        improved=advect(q+.43*(q-reverse),u,v)
        hi=ndi.maximum_filter(prediction,3)
        lo=ndi.minimum_filter(prediction,3)
        return improved.clip(lo,hi)

    kx=fftfreq(n).astype('f')[None,:]
    ky=kx.T
    metric=kx*kx+ky*ky
    metric[0,0]=1.
    def project(u,v):
        a,b=fft2(u),fft2(v)
        div=(a*kx+b*ky)/metric
        return ifft2(a-kx*div).real,ifft2(b-ky*div).real

    u=.391*field(n,[7,14,28,56,112])
    v=.463*field(n,[7,14,28,56,112])
    u+=px*gaussian(0,-2.,33.)*.128
    v-=gaussian(1,1,25.)*3.1
    mass=.368*gaussian(0.,2.,26.)
    for i in range(23):
        angle=i*2.399
        r=rng.uniform(13.,42.)
        a,b=r*np.cos(angle),r*np.sin(angle)
        portion=gaussian(a,b,rng.uniform(6.,21.))
        mass+=portion*rng.uniform(.19,.62)
        u+=portion*np.cos(angle)*rng.uniform(.8,2.7)
        v+=portion*np.sin(angle)*rng.uniform(.8,2.7)
    mass*=np.maximum(.0,.914+field(n,[13,26,52,104],.586)*.19)
    border=np.clip((.477*n-np.hypot(px,y-n*.5))/(n*.108),0.,1.)
    border*=border*(3.-2.*border)
    frames=[]
    for i in range(96):
        u,v=project(u,v)
        u*=.987
        v*=.988
        omega=grad(v)[0]-grad(u)[1]
        fx,fy=grad(np.abs(omega))
        scale=.288*omega/(np.sqrt(fx*fx+fy*fy)+.0001)
        u+=fy*scale
        v-=fx*scale+.042*mass
        if i%2==0:
            den=border*np.maximum(0.,1.-np.exp(-1.36*mass))
            thick=ndi.gaussian_filter(den,3.8)*.6+den*.4
            dx,dy=grad(thick)
            frames.append(np.stack((den,.5+3.9*dx,.5+3.9*dy),axis=-1))
        mass=bfecc(mass,u,v)*.988
        u,v=bfecc(u,u,v),bfecc(v,u,v)
    atlas=np.array(frames).reshape(6,8,n,n,3).transpose(0,2,1,3,4).reshape(6*n,8*n,3)
    emit("Aerosol",atlas)


if __name__=="__main__":
    gas()
    curl()

