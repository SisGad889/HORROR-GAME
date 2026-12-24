"""Nonlinear throat transients, fluid release and blood impacts for the crawler."""
import numpy as np
from foley import SR, timeline, save, sine, band, gain, env, fade, glob, slow, rnd


def larynx(t, pitch, scale):
    x = sine(pitch, t)
    y = sine(pitch*.495+slow(t, 18)*3.1, t)
    breath = band(t, 120, 1390)*(.63+.27*y+.23*x) + .21*band(t, 1800, 4890)
    throat = np.tanh((1.1*x+.875*y+.124*breath + .19*slow(t, 82))*4.7)
    edges = np.gradient(throat)*SR*.014
    spectral = np.zeros_like(t)
    for k, (low, high, amount) in enumerate([(62, 139, .83), (240, 460, 1.33), (591, 1085, .82), (1541, 2024, .45), (2512, 3270, .22)]):
        spectral += amount*band(t, low*scale, high*scale, edges)
    return gain(spectral + .739*breath + .572*band(t, 42, 139, throat) + .28*band(t, 219, 441, throat))


def bank():
    for i in range(3):
        t = timeline(rnd(.347, .48))
        base = rnd(48., 68.)
        pitch = base*(.81+.91*env(t, .008, .091)+.165*slow(t, 12.)+.061*slow(t, 49.))
        x = larynx(t, pitch, rnd(.81, 1.08))*env(t, .006, .106)
        x += .41*band(t, 58., 169.)*env(t, .015, .116)+.247*glob(t, .59, 13, .047)
        save(f'bark{i}', x, soft=.89, decay=.27)
        t = timeline(.582)
        pitch = 49.+32*env(t, .019, .13)+12*slow(t, 7.)
        x = np.zeros_like(t)
        for t0, w in [(0., .62), (.134, .86), (.26, 1.)]:
            x += w*(larynx(t, pitch, .77)+.31*band(t, 125, 644))*env(t, .052, .08, t0)
            x += .58*glob(t, .59, 13, t0)
        save(f'heave{i}', x*fade((.449-t)/.11), decay=.24)
        t = timeline(rnd(.61, .83))
        pitch = 51+31*env(t, .028, .17)+7.*slow(t, 23.)
        x = .89*larynx(t, pitch, .89)*env(t, .007, .112)
        x += .54*band(t, 164, 1214)*env(t, .022, .16)
        x += glob(t, .53, 56, .023)+.75*glob(t, .84, 36, .144)+.41*glob(t, 1.21, 28, .338)
        save(f'spew{i}', x, decay=.26)
        t = timeline(rnd(.343, .471))
        x = .78*band(t, 143, 441)*env(t, .002, .051)
        x += .59*band(t, 357, 1510)*env(t, .006, .095)
        x += .51*band(t, 1661, 5548)*env(t, .001, .021)+glob(t, 1.32, 27, .019)
        save(f'wet{i}', x, decay=.18)


def howl():
    # The subharmonic and two much lighter false folds break into separate
    # registers under load. Keep the energy envelope aligned with the jaw.
    for i,base in enumerate((71., 83., 64.)):
        t=timeline(1.455)
        crest=fade(t/.104)*fade((1.235-t)/.296)
        bend=np.interp(t,[.0,.061,.118,.292,.41,.69,.83,1.119,1.36],
                       np.array([.78,1.43,1.95,1.59,1.39,1.81,1.42,.911,.69]) * rnd(.95,1.04))
        tremor=sine(8.61+1.91*slow(t,4.),t)
        pitch=base*bend*(1.+.066*tremor+.052*slow(t,19.)+.029*slow(t,97.))
        x=larynx(t,pitch,.957-i*.043)
        f0=sine(pitch*.496,t)+.27*sine(pitch*.246,t)
        brittle=np.tanh(2.84*sine(pitch*1.52+9*slow(t,11.),t)+f0)
        resonance=band(t,135,308,brittle)*.68+band(t,672,1093,brittle)*.43
        rasp=band(t,1740,3410,brittle+.018*band(t,241,2810))
        tract=(.78*x+.47*f0+.42*resonance+.155*rasp)*(1.+.13*tremor+.091*slow(t,49.))
        upper=np.maximum(.0,sine(4.+slow(t,6.),t))
        cry=larynx(t,pitch*2.56+slow(t,19.)*19.,1.43)
        voice=np.tanh(tract*.87)+(.112+.113*upper)*cry+.157*band(t,180,2548)
        wet=.224*glob(t,.78,56,.04)+.31*glob(t,.74,44,.81)
        start=band(t,78,204)*env(t,.013,.124)+.56*band(t,181,1270)*env(t,.008,.047)
        finish=.31*larynx(t,42.+slow(t,17.)*5.,.66)*env(t,.019,.143,1.063)
        save(f'roar{i}',voice*crest+wet+start*.58+finish,soft=1.13,decay=.322)
        t=timeline(.429)
        intake=.52*band(t,104,475)+.28*band(t,1225,2571)
        save(f'inrush{i}',intake*env(t,.066,.234)+glob(t,.62,14,.0)*.44,decay=.164)


if __name__ == '__main__':
    bank()
    howl()
