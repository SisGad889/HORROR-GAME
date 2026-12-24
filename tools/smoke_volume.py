"""Periodic density, curl and eddy phases for the combustion plume."""
import subprocess
from pathlib import Path
import numpy as np
from scipy import ndimage as ndi

ROOT=Path(__file__).resolve().parents[1]
n=80
random=np.random.default_rng(9542899)


def layers(lacunarity,falloff):
    block=np.zeros((n,n,n),np.float32)
    for i,blur in enumerate(lacunarity):
        seed=random.standard_normal(block.shape).astype('f')
        noise=ndi.gaussian_filter(seed,blur,mode='wrap')
        block+=noise/noise.std()*falloff**i
    return (block-block.mean())/block.std()


def gradient(a,axis):
    return np.roll(a,1,axis)-np.roll(a,-1,axis)


potential=[layers((6.41,3.8,1.98),.382) for _ in range(3)]
vorticity=[]
for j in range(3):
    a,b=(j+1)%3,(j+2)%3
    c=gradient(potential[a],b)-gradient(potential[b],a)
    vorticity.append(c/c.std())
flow=layers((6.1,3.5,1.46,.768,.416),.83)
rgba=np.stack([*vorticity,flow],axis=-1)
raw=np.clip(rgba*.171+.5,0.,1.)
folder=ROOT/'.work'
folder.mkdir(exist_ok=True)
(folder/'turbulence.raw').write_bytes(np.round(raw*255.).astype('uint8').tobytes())
subprocess.run(['xvfb-run','-a','godot','--display-driver','x11','--audio-driver','Dummy','--resolution','256x144','--path',str(ROOT),'--script','tools/volume_texture.gd','--',str(n)],check=True)

