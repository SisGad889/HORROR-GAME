"""Generate the beam falloff and material wear maps."""
from pathlib import Path
import math
import cv2 as cv
import numpy as np
from PIL import Image
import weathering as noise

OUT=Path(__file__).resolve().parents[1]/'assets/player'
N=1024
noise.N=N
rng=np.random.default_rng(1285)

def fade(a,b,x):
    t=np.clip((x-a)/(b-a),0.,1.)
    return t*t*(3.-2.*t)

def cookie():
    x,y=np.meshgrid(np.linspace(-1,1,N),np.linspace(-1,1,N))
    dust=noise.fbm(15,6,.71)
    a=np.arctan2(y,x)
    r=np.hypot(x,y)
    ring=r+.004*np.sin(23*a)+.003*np.cos(13*a)+.002*noise.fbm(6,5,.57)
    sector=.5+.4*np.sin(a*7.+.23)+.1*np.cos(29.*a-r*.35)
    # The matte inner reflector throws a broad skirt outside the hotspot.
    beam=(.708+.202*fade(.552,.109,ring))*fade(.996,.71,ring)
    beam+=.064*fade(.91,.42,r)*np.exp(-((ring-.58)/.048)**2)*sector
    beam+=.034*np.exp(-((ring-.77)/.023)**2)
    beam*=1.+.017*dust+.031*np.cos(25*ring)
    c=np.stack((beam,beam*(1.-.044*r),beam*(1.-.106*r)),2)
    Image.fromarray((np.clip(c,0.,1.)**(1/2.2)*255).astype('uint8')).save(OUT/'Reflector.png')

def leather():
    scuffs=np.zeros((N,N),'f')
    for _ in range(2364):
        x,y=rng.uniform(-55.,1050.,size=2)
        a=rng.uniform(0.,2*math.pi)
        l=rng.exponential(9.)
        amp=float(rng.uniform(.31,1.))
        cv.line(scuffs,(int(x),int(y)),(int(x+l*math.cos(a)),int(y+l*math.sin(a))),amp,1)
    scuffs=cv.GaussianBlur(scuffs,(3,3),.61)
    pit=noise.fbm(20,8,.824)
    dirt=noise.fbm(5,8,.73)
    thread=noise.fbm(24,7,.80,.17)
    metal=noise.sat(.5+.18*pit+.094*dirt+.17*thread+.49*scuffs)
    loss=noise.sat(.5+.16*dirt+.13*pit+scuffs)
    noise.save('Abrasion',np.stack((metal,loss,noise.sat(scuffs*1.14+.051*pit)),2),OUT)

if __name__=='__main__':
    cookie()
    leather()
