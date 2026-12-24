"""Three dry enamel clusters with body-conducted jaw resonance."""
from foley import save, timeline, band, env, rnd, rng, glob
from impact_sounds import modes
import numpy as np


def main():
    rng.bit_generator.state=np.random.default_rng(451297).bit_generator.state
    for i in range(3):
        t=timeline(.231)
        x=band(t,1680,7020)*env(t,.00016,.0026)
        # Different tips meet first at each angle of closure.
        for j in range(11):
            a=0. if j==0 else .00096+rng.exponential(.0048)
            power=np.exp(-a/.009)*rnd(.64,1.14)
            x+=power*modes(t,(1170,2120,3854,4797,7809),rnd(.0028,.0081),rnd(.64,1.46),a)
            x+=band(t,2819,11507)*power*env(t,.00011,.00174,a)
        x+=1.46*modes(t,(146,257,414,970),.031,rnd(.822,1.233),.0014)
        x+=band(t,96,526)*env(t,.00039,.019,.00065)
        x+=.19*glob(t,2.1,14,.019)
        save(f'teeth{i}',x,soft=.971,decay=.107)


if __name__=='__main__':
    main()
