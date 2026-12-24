"""Variable-pitch gush over the teeth and a separate landing patter.
The runtime modulates each layer from fluid flux at the corresponding end.
"""
import numpy as np
from foley import timeline, glob, band, gain, env, save, slow, rnd, rng, SR


def texture(landing):
    t = timeline(2.344)
    lumpy = np.clip(.7 + .25*slow(t, 14) + .18*slow(t, 57), .06, 1.6)
    jet = band(t, 90, 392) * .49 + band(t, 238, 1221) * .54
    buzz = band(t, 823, 5763) * .28 + band(t, 4320, 9221) * .118
    droplets = np.zeros_like(t)
    for k in range(91 if landing else 43):
        start = rnd(-.041, t[-1])
        bend = rnd(.79, 3.73) if landing else rnd(.46, 1.23)
        droplets += glob(t,bend,6,max(0.,start)) * rnd(.21,.88)
    pulses = np.zeros_like(t)
    for _ in range(211 if landing else 61):
        j = int(rnd(.0,t[-1]) * SR)
        u = t[:min(len(t)-j,int(.108*SR))]
        if len(u)<8: continue
        atk = rnd(.00022, .0011)
        rel = rnd(.003, .013)
        center = rnd(124.,538.) * (2.31 if landing else 1.)
        one = np.sin(2*np.pi*center*u*(1+u*7.41))
        surface = .87*one + .55*band(u, 282, rnd(3161,7291))
        pulses[j:j+len(u)] += env(u, atk, rel) * surface * rnd(.3,1.3)
    popping = gain(pulses)*.54 + gain(droplets)*.617
    return (jet + buzz*(1.68 if landing else .725))*lumpy + popping


if __name__ == '__main__':
    rng.bit_generator.state = np.random.default_rng(413186).bit_generator.state
    for name in ['gullet', 'patter']:
        for k in range(3):
            save('foley/'+name+str(k), texture(name=='patter'), decay=0., soft=.713)
