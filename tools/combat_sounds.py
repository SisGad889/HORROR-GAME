"""Generate dry mono sources for the gallery. The room is solved at runtime.
Run from the root with the Python environment described in requirements.txt.
"""
from pathlib import Path
import numpy as np
from voice_lab import RATE, ROOT, frame, ease, norm, bpf, save, jitter

OUT=ROOT/'assets/audio/combat'
rng=np.random.default_rng(411069)
u=rng.uniform
TAU=np.pi*2


def env(t,when,length,rise=.00038):
    age=t-when
    return ease(age/rise)*np.exp(-np.maximum(age,0.)/length)


def air(t,lo,hi):
    return norm(bpf(rng.normal(size=len(t)),lo,hi),-6.)


def modes(t,partials,delay,decay=0.034,scale=1.,bend=.09):
    wave=np.zeros_like(t)
    segment=np.maximum(.0,t-delay)
    for i,f in enumerate(partials):
        pitch=scale*f*u(.969,1.027)
        angle=TAU*pitch*(segment+bend*.013*(1-np.exp(-segment/.013)))+u(-.35,.15)
        ring=decay*(1.-.52*i/len(partials))*u(.762,1.18)
        wave+=np.sin(angle)*env(t,delay,ring)*u(.68,1.17)/(1+.35*i)
    return wave


def fall(t,pitch,low,period):
    return np.sin(TAU*(low*t+(pitch-low)*period*(1-np.exp(-t/period))))


def shot():
    t=frame(.438)
    # A short gas pulse, a moving resonant front and a noisy high-frequency
    # tear. The shared corridor impulse response follows the weapon in 3D.
    shift=u(.92,1.07)
    leading=fall(t,421*shift,56*shift,.0065)
    y=.91*leading*env(t,0,.053,.00113)
    y+=.8*air(t,45,245)*env(t,.0009,.081)
    y+=1.36*air(t,180,1360)*env(t,.0013,.036)
    y+=2.8*air(t,737,6400)*env(t,.0002,.0123,.00022)
    y+=1.51*air(t,3328,13180)*env(t,.00045,.0062)
    y+=.751*modes(t,(93,186,311,457,740),.00086,.036,shift,.24)
    y+=.414*air(t,81,667)*env(t,.013,.081,.008)
    y+=.138*air(t,674,3330)*env(t,.017,.066,.007)
    y+=.44*modes(t,(1125,2315,2683,4408,6738),.013,.018,shift)
    return np.tanh(y*1.24)*.525+.15*y


def globules(t,salt,offset,release,viscous):
    y=np.zeros_like(t)
    # Each small air pocket rises in pitch as the bubble collapses.
    for i in range(salt):
        delay=offset+min(t[-1]-.015,rng.exponential(release))
        dt=np.maximum(0.,t-delay)
        f=u(113.,687.)*viscous
        tau=u(.0026,.018)
        phi=f*TAU*(dt+u(.24,1.63)*(dt-.006*(1-np.exp(-dt/.006))))
        y+=u(.1,.674)*np.sin(phi)*env(t,delay,tau,.00065)
        if i%2==0:
            y+=u(.042,.291)*air(t,765,3200)*env(t,delay,.005)
    return y


def bite(kind):
    tear=kind in ['tear','cut','out']
    eye=kind=='socket'
    hit=kind in ['pierce','socket','plunge','pulp']
    duration={'socket':.42,'pierce':.33,'cut':.38,'plunge':.24,'out':.49,'tear':.244,'pulp':.207}[kind]
    t=frame(duration)
    y=np.zeros_like(t)
    if hit:
        depth=u(.83,1.18)
        y+=.89*fall(t,286*depth,63*depth,.009)*env(t,.0,.046,.001)
        y+=.39*modes(t,(84,172,267,538),.0014,.032,depth,.267)
        y+=1.24*air(t,46,581)*env(t,.0,.034)
    delay=.002 if kind!='out' else .073
    if kind=='out':
        y+=air(t,97,751)*ease(t/.069)*env(t,0,.082,.014)
        y+=.43*fall(t,621,117,.054)*env(t,.033,.059,.011)
    f={'socket':1.33,'pierce':.81,'cut':1.17,'plunge':.76,'out':.92,'tear':.62,'pulp':.73}[kind]
    y+=.413*globules(t,29 if tear or eye else 15,delay,.078 if tear else .046,f)
    y+=air(t,167,1390)*env(t,delay,.040 if hit else .064)
    y+=.472*air(t,854,4240)*env(t,delay+.002,.065,.997e-3)*(1.+.41*jitter(rng,t,94))
    y+=.31*air(t,2910,9680)*env(t,delay,.039)
    for i in range(19 if tear or eye else 7):
        dt=delay+rng.exponential(.043 if tear else .015)
        y+=u(.21,.71)*air(t,369,4660)*env(t,dt,u(.001,.008),.00019)
    if eye or kind=='pierce':
        y+=.671*air(t,1920,9910)*env(t,.001,.012)
        y+=.336*modes(t,(361,681,990,1906,3176),.001,.016,u(.91,1.1))
    if kind=='cut':
        y+=air(t,1129,6261)*env(t,0,.073,.035)*(.75+.4*jitter(rng,t,126))
    return np.tanh(y*.91)


def chips(kind):
    t=frame(.31)
    bone=kind=='crown'
    lose=kind=='chip'
    if bone:
        y=.75*air(t,270,920)*env(t,.00034,.032)
        y+=1.22*air(t,1773,7480)*env(t,.0012,.012)
        y+=.32*globules(t,11,.011,.029,.84)
        y+=.77*modes(t,(953,1437,1851,3727,7240),.0004,.022,u(.81,1.14))
        for i in range(8):
            y+=air(t,562,8430)*u(.256,.84)*env(t,u(.003,.051),u(.0012,.005))
    else:
        # A tooth or empty case hits dusty cement. Only the leading edge
        # can vibrate freely. Debris then skitters over rough aggregate,
        # with each subsequent bounce supplied by its rigid body.
        bank=((574,1130,2302,3617,4438,6323) if lose else (1423,2335,3916,5289,7473))
        y=.267*modes(t,bank,.0,.0048 if lose else .0082,u(.921,1.09),.178)
        grit=air(t,1470,8490)
        scrape=air(t,426,2628)
        y+=grit*env(t,0,.0047)
        y+=.78*scrape*env(t,.0006,.0091)
        y+=.46*air(t,167,593)*env(t,.0014,.014)
        y+=(.21*grit+.29*scrape)*env(t,.004,.013,.002)*(1.+.33*np.tanh(grit*scrape*7.))
        if not lose:
            y+=.137*modes(t,(2844,4157,8336),.004,.0059,u(.96,1.07),.134)
            y+=.271*grit*env(t,.005,.009)
        y=y[:round(.117*RATE)]
    return np.tanh(y*.894)


def mechanism(kind):
    t=frame(.39 if kind.startswith('mag') else .245)
    times={
        'magout':[(.001,.71,1.24),(.013,.41,1.1),(.101,.874,.72),(.151,.42,.991)],
        'magin':[(.004,.306,1.),(.048,.22,1.),(.081,1.01,.71),(.095,.68,.94),(.13,.12,1.23)],
        'cycle':[(.001,.73,.752),(.031,1.,.823),(.047,.68,.91),(.089,.12,1.23)],
        'lock':[(.001,.69,.674),(.021,.573,.892)],
        'dry':[(.001,.871,1.28),(.019,.37,1.37)],
        'sheath':[(.013,.627,.76),(.111,.471,1.42)]
    }[kind]
    y=np.zeros_like(t)
    for when,gain,pitch in times:
        shift=u(.946,1.051)*pitch
        at=when*u(.918,1.075)
        if kind=='sheath':
            # Canvas and leather damp the buckle as it closes on the slide.
            y+=.49*gain*modes(t,(307,514,784,1197,1760,3149,4212),at,.0048,shift,.193)
        else:
            decay=.009 if kind=='dry' else .018
            y+=gain*modes(t,(412,837,1483,1754,2779,4378,7182),at,decay,shift,.016)
        y+=gain*air(t,980,11000)*env(t,at,u(.003,.014))
        y+=gain*.641*air(t,171,1407)*env(t,at,u(.006,.021))
    y+=.283*air(t,534,7852)*env(t,.004,.046,.011)*(.89+.5*jitter(rng,t,171))
    if kind in ['sheath','magin','magout']:
        y+=.221*air(t,157,759)*env(t,.012,.104,.032)
        y+=.447*air(t,623,5948)*env(t,.007,.063,.029)*(.58+.37*jitter(rng,t,237))
        if kind=='sheath':
            y+=.127*modes(t,(683,1301,2839,4964),.061,.006,.93,.124)
    return np.tanh(y*.871)


def swing():
    t=frame(.246)
    wind=u(.056,.076)
    movement=np.exp(-((t-wind)/.032)**2)
    y=air(t,71,355)*movement
    y+=.571*air(t,345,2162)*movement**2
    y+=.151*air(t,2670,7234)*np.exp(-((t-wind+.009)/.023)**2)
    y+=.237*air(t,121,823)*env(t,.059,.045,.009)
    y+=.096*air(t,1225,2253)*env(t,.062,.032)
    return np.tanh(y*1.42)


def masonry(kind):
    t=frame(.49 if kind=='dust' else .367)
    if kind=='dust':
        y=.81*air(t,59,201)*env(t,.003,.121,.014)
        y+=.314*air(t,659,3549)*env(t,.008,.093,.028)
        y+=.68*air(t,198,558)*env(t,.024,.094,.035)
        for i in range(42):
            y+=.68*air(t,237,3900)*env(t,rng.exponential(.094),u(.0012,.012))
    elif kind=='breakwall':
        y=.971*modes(t,(48,72,105,205),.0,.084,.832,.25)
        y+=1.23*air(t,47,422)*env(t,0,.069)
        y+=.63*air(t,588,9273)*env(t,0,.053)
        for i in range(27):
            delay=rng.exponential(.053)
            y+=u(.276,.716)*air(t,201,3830)*env(t,delay,.011)
    else:
        y=.71*air(t,84,942)*env(t,.0,.032)
        y+=1.3*air(t,537,6347)*env(t,.001,.013)
        y+=.49*air(t,2873,10323)*env(t,.001,.016)
        for i in range(17):
            y+=.68*air(t,611,6701)*env(t,rng.exponential(.041),u(.0011,.0081))
    return np.tanh(y*1.094)


def create():
    OUT.mkdir(exist_ok=True,parents=True)
    for i in range(4):
        save(f'discharge{i}',shot(),-13.33,folder=OUT)
        for kind in ('crown','chip','brass'):
            save(f'{kind}{i}',chips(kind),-17.41,folder=OUT)
        for kind in ('socket','pierce','cut','plunge','out','tear','pulp'):
            save(f'{kind}{i}',bite(kind),-15.91,folder=OUT)
        for kind in ('magin','magout','cycle','lock','dry','sheath'):
            save(f'{kind}{i}',mechanism(kind),-16.89,folder=OUT)
        save(f'whip{i}',swing(),-17.1,folder=OUT)
        for kind in ('dust','breakwall','plaster'):
            save(f'{kind}{i}',masonry(kind),-15.7,folder=OUT)


if __name__=='__main__':
    create()
