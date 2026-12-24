"""Resonant foley for the forelimbs, water, timber, drums and masonry."""
import numpy as np
from foley import SR, timeline, save, sine, band, gain, env, fade, glob, slow, rnd, rng


def modes(t,partials,decay,shift,at=.0):
    out=np.zeros_like(t)
    for i,f in enumerate(partials):
        damping=decay*(1.-.72*(i/len(partials)))*rnd(.65,1.36)
        out+=sine(f*shift*rnd(.963,1.032),t)*env(t,.00071,damping,at)*rnd(.35,1.)/(1.+.365*i)
    return out


def timber(t,shift,delay=.0):
    return (.82*modes(t,(93.,226.,286.,617.,1490.),.071,shift,delay)+
            .64*band(t,127,1625)*env(t,.00049,.015,delay)+
            .22*band(t,2419,3977)*env(t,.0002,.006,delay))


def effects():
    for i in range(3):
        t=timeline(.935)
        d=env(t,.004,.161)
        sub=sine(48.+73.*np.exp(-t/.031),t)
        x=.55*sub*d+.85*band(t,39,89)*d+.57*band(t,69,250)*env(t,.0032,.076)
        x+=.68*band(t,297,1383)*env(t,.0013,.032)+.39*glob(t,.526,43,.026)
        x+=.265*modes(t,[65,103,206],.18,.92,.032)
        save(f'slam{i}',x,soft=.971,decay=.335)
        t=timeline(.373)
        u0=rnd(.079,.116)
        thrust=np.exp(-((t-u0)/.059)**2)
        x=band(t,55,315)*thrust+.34*band(t,460,1422)*thrust*(1.+.17*slow(t,34.))
        x+=.32*band(t,1838,4217)*env(t,.009,.057,u0)
        x+=.34*glob(t,1.1,14,u0)
        save(f'rake{i}',x,decay=.203)
        t=timeline(.323)
        x=np.zeros_like(t)
        for k in range(5):
            delay=rnd(.0,.049)
            x+=modes(t,[256,438,1007,3687],.019,rnd(.7,1.51),delay)
            x+=band(t,758,3934)*env(t,.0004,.0048,delay)
        save(f'knuckle{i}',x,decay=.081)
        t=timeline(.73)
        x=timber(t,rnd(.81,1.11))+.405*timber(t,rnd(.67,1.15),rnd(.031,.153))
        save(f'wood{i}',x,soft=.822)
        t=timeline(.958)
        x=.83*timber(t,.661)
        # Compressed fibres give way over a few milliseconds, followed by
        # lower resonances in the pieces which strike one another.
        for k in range(21):
            offset=rng.exponential(.064)+.008
            x+=timber(t,rnd(.91,2.38),offset)*rnd(.091,.46)
            x+=band(t,1670,7600)*env(t,.0002,rnd(.0012,.0123),offset)*.29
        x+=.38*timber(t,1.51,.19)+.182*timber(t,1.193,.379)
        save(f'splinter{i}',x,decay=.248)
        t=timeline(1.528)
        x=band(t,118,462)*env(t,.00091,.052)+.51*band(t,530,4684)*env(t,.00061,.016)
        x+=.97*modes(t,[83,187,269,376,442,801,1652,1847,2914],.319,rnd(.811,1.153))
        x+=.21*modes(t,[69,241,358,1076,2843],.127,rnd(.781,1.064),.031)
        x+=.21*band(t,31,147)*env(t,.006,.262)
        save(f'drum{i}',x,decay=.19)
        t=timeline(.653)
        x=.63*band(t,85,422)*env(t,.001,.031)+.58*band(t,462,3214)*env(t,.00035,.016)
        for k in range(14):
            x+=.23*modes(t,[320,723,834,1641,4298],rnd(.004,.035),rnd(.764,2.1),rng.exponential(.074))
        save(f'rock{i}',x,decay=.19)
        t=timeline(.79)
        x=.84*band(t,123,448)*env(t,.004,.059)+.5*band(t,521,2112)*env(t,.012,.087)
        x+=.39*band(t,1527,5823)*env(t,.032,.069)+glob(t,1.621,98,.044)*.768
        x+=.28*glob(t,2.39,41,rnd(.122,.182))
        save(f'slosh{i}',x,decay=.184)


if __name__=='__main__':
    effects()
