"""Initial, shorter register of a two-part pursuit scream."""
import numpy as np
from throat import larynx
from foley import timeline, save, sine, band, env, fade, glob, slow

def build():
    for k,root in enumerate((79.,68.,88.)):
        t=timeline(.823)
        drive=np.interp(t,[0.,.044,.157,.259,.303,.394,.578,.665,.763],[.7,1.52,1.81,1.47,1.57,1.98,1.21,.76,.58])
        flutter=sine(10.43+2.01*slow(t,5.),t)
        pitch=root*drive*(1.+.037*slow(t,46.)+.046*flutter)
        low=sine(pitch*.496,t)+.34*sine(pitch*.238,t)
        raw=larynx(t,pitch,.868+k*.066)
        tearing=larynx(t,pitch*2.35+slow(t,18.)*21.,1.43)
        formant=band(t,513,1281,np.tanh(2.42*raw+low+tearing*.27))
        hiss=band(t,190,4241)*(.112+.092*flutter)
        crest=fade(t/.063)*fade((.698-t)/.119)
        voice=np.tanh(.732*raw+.602*low+.42*formant+hiss)+tearing*.174
        attack=band(t,91,201)*env(t,.011,.078)+.43*band(t,311,1910)*env(t,.011,.041)
        stop=.42*larynx(t,57.+slow(t,8.)*8.,.72)*env(t,.006,.056,.592)
        save(f'yelp{k}',voice*crest+.32*glob(t,.78,56,.042)+attack*.57+stop,soft=1.19,decay=.183)

if __name__=='__main__':build()
