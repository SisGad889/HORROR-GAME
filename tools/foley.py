"""Small deterministic sound bank. All audio is synthesized here, with no samples."""
from pathlib import Path
import numpy as np
from scipy import signal
from scipy.ndimage import gaussian_filter1d
import soundfile as sf

OUT=Path(__file__).resolve().parents[1]/'assets/audio'
OUT.mkdir(exist_ok=True,parents=True)
rng=np.random.default_rng(167055)
SR=44100
TAU=2*np.pi
rnd=rng.uniform


def timeline(dt):
    return np.arange(round(SR*dt))/SR


def gain(x):
    return x/(np.sqrt(np.mean(x*x))+1e-10)


def band(t,lo,hi,x=None,n=2):
    if x is None:x=rng.normal(size=len(t))
    return gain(signal.sosfilt(signal.butter(n,[lo,hi],fs=SR,output='sos',btype='bandpass'),x))


def slow(t,hz):
    return gain(np.interp(t,np.linspace(t[0],t[-1],max(3,round(t[-1]*hz))),rng.normal(size=max(3,round(t[-1]*hz)))))


def sine(hz,t):
    return np.sin(TAU*(hz*t if np.ndim(hz)==0 else np.cumsum(hz)/SR))


def env(t,atk,rel,delay=0.):
    x=np.maximum(0.,t-delay)
    return (1.-np.exp(-x/atk))*np.exp(-x/rel)


def fade(x):
    return np.clip(x,0.,1.)


def echo(x,room=.2):
    y=x.copy()
    for pos,a in [(.016,.68),(.028,.44),(.045,.41),(.079,.32),(.151,.236),(.226,.132)]:
        off=int(pos*SR*rnd(.89,1.08))
        y[off:]+=room*a*x[:-off]
    return y


def save(name,x,decay=.18,soft=1.,loop=False):
    if not loop:
        x=echo(x,decay)
        t=np.arange(len(x))/SR
        x*=fade(t/.0011)*fade((t[-1]-t)/.042)
    else:
        length=round(.431*SR)
        b=np.linspace(0,1,length)
        if x.ndim==2:b=b[:,None]
        # Overlap a short lead-in with the tail for a seamless join.
        x[-length:]=x[-length:]*np.sqrt(1-b)+x[:length]*np.sqrt(b)
        x=x[length:]
    x=np.tanh(soft*x/(np.percentile(np.abs(x),99.71)+1.e-7))
    x*=.854/max(1e-7,np.max(np.abs(x)))
    if loop:
        sf.write(OUT/(name+'.ogg'),x,SR,format='OGG',subtype='VORBIS')
    else:
        sf.write(OUT/(name+'.wav'),x,SR,subtype='PCM_16')


def glob(t,gain_=1.,rate=14,offset=.0,damping=1.):
    # A resonant cavity above the water surface. Smaller bubbles ring higher.
    sound=np.zeros_like(t)
    for i in range(rate):
        start=round((offset+rng.exponential(.058))*SR)
        f0=rnd(138.,527.)*gain_
        decay=rnd(.004,.032)*damping
        s=t[:min(round(decay*8*SR),max(0,len(t)-start))]
        if not len(s):continue
        f=f0*(1.+rnd(.06,1.21)*(1.-np.exp(-s/.021)))
        value=(sine(f,s)+.32*sine(f*2.174,s))*env(s,.0009,decay)*rnd(.17,.61)
        sound[start:start+len(s)]+=value
    return sound


def growl(t,part):
    # Nonlinear pulse train, two moving laryngeal sources and a band of air.
    event=part=='strike'
    amp=fade(t/(.137 if event else .32))**.81*fade((t[-1]-t)/(.27 if event else .48))**1.4
    closure=t/t[-1]
    fundamental=(41.3+6*slow(t,5.)+1.6*slow(t,41.))
    if event:fundamental+=24.*np.sin(np.pi*closure)**2+15.*closure
    else:fundamental+=8.*np.sin(TAU*closure)
    a=sine(fundamental,t)
    b=sine(fundamental*.493+1.3*slow(t,11.),t)
    fold=np.tanh((a+.52*b+.073*band(t,8,785))*4.)
    pulse=np.gradient(fold)*SR*.014
    rumble=band(t,42,99,fold)
    formants=band(t,184.,363.,pulse)+.68*band(t,625,941,pulse)+.17*band(t,1910,2590,pulse)
    air=band(t,80,540)*.72+.41*band(t,472,1187)+.21*band(t,1710,3711)
    rasp=air*(.56+.31*a+.12*b+.15*slow(t,41.))
    x=rasp*(1.17 if event else 1.73)+rumble*.43+formants*(.94 if event else .442)
    x*=amp*(.74+.12*slow(t,7.))*(.84+.13*np.sin(11.*t))
    if event:
        x+=.68*band(t,38.,89.)*env(t,.11,.52)
        x+=glob(t,.87,23,.424)
    else:
        x+=.42*glob(t,.67,33,rnd(.28,.64))+.28*glob(t,.48,16,1.23)
    return x


def impact(i,kind):
    t=timeline(.927)
    damp=rnd(.053,.081)
    thump=(.77*band(t,37,96)+sine(56.+173.*np.exp(-t/.031),t))*env(t,.003,damp)
    skin=band(t,172.,622.)*env(t,.002,.057)
    slap=band(t,763,2882)*env(t,.0012,.038)
    mist=band(t,2120,7670)*env(t,.0093,.116)
    if kind=='palm':
        x=thump+.68*skin+.26*slap+.09*mist+glob(t,.81,27,damping=.52)*.49
        for j in range(5):
            x+=.136*band(t,1630,3950)*env(t,.001,.012,rnd(.0,.056))
        return x
    if kind=='step':
        return .72*thump+.58*skin+.23*slap+.084*mist+glob(t,2.,11)*.235+.22*band(t,424,1845)*env(t,.012,.075,.069)
    if kind=='adhere':
        return .46*thump+.72*skin+.12*slap+glob(t,.66,17,damping=.55)*.56+.21*sine(149.+381*np.exp(-t/.012),t)*env(t,.002,.023)
    if kind=='peel':
        return .37*skin+.59*glob(t,1.07,9,.044,.48)+band(t,702,3903)*env(t,.021,.068)*.133
    if kind=='claw':
        x=.431*slap+.44*skin+.186*thump
        for j in range(4):
            x+=.18*band(t,1008.,4986.)*env(t,.002,.023,rnd(.0,.11))
        return x+.41*band(t,691.,1455.)*env(t,.019,.092)
    if kind=='pipe':
        x=.64*thump+.57*skin+.27*slap
        for j,f in enumerate([119.,210.,313.,502.,938.,1660.]):
            hz=f*(1.+.057*i)*(.82+.39*np.exp(-t/.016))
            x+=sine(hz,t)*env(t,.001,.068/(1.+j*.91))*.479/(1.+.55*j)
        return x+.25*band(t,536.,2610.)*env(t,.009,.055,.014)
    if kind=='snap':
        x=1.28*thump+.74*skin+.57*slap+.146*mist+.57*glob(t,1.09,21,damping=.52)
        x+=.41*band(t,37.,125.)*env(t,.009,.121)
        for j in range(11):
            start=rnd(.0,.118)
            x+=.33*band(t,1244.,5830.)*env(t,.0009,rnd(.004,.023),start)
        return x
    if kind=='splash':
        return .34*mist+.74*glob(t,1.73,8,damping=.4)+.43*skin
    return .57*slap+1.13*band(t,2200,7780)*env(t,.00044,.011)+.76*band(t,1409,2950)*env(t,.00042,.02,.063)


def ambient():
    t=timeline(22.84)
    drone=.62*band(t,27,83)+.207*band(t,96,214)
    pipes=.21*sine(49.899,t)+.17*sine(99.93,t)+.153*sine(102.16,t)
    wind=band(t,114,311)+.37*band(t,580,1643)+.117*band(t,1423,4018)
    base=drone+pipes+wind*(.244+.081*slow(t,.79))
    mix=[]
    for i in range(2):
        breath=.216*band(t,31,107)+.093*band(t,300,860)
        air=base+breath+.092*band(t,1685,2457)*(.68+.21*slow(t,.81))
        for start in [4.1,9.37,9.56,16.9,19.5]:
            air+=rnd(.16,.23)*wind*env(t,.063,.329,start+rnd(.0,.131))
            air+=.68*band(t,339.,763.)*env(t,.019,.136,start)
        mix.append(air)
    save('plant',np.stack(mix,1),loop=True)
    t=timeline(6.928)
    drag=band(t,51.,184.)+.53*band(t,183.,374.)+.28*band(t,618.,1774.)
    x=drag*(.62+.192*slow(t,4.2))+.21*band(t,1283,2480)*slow(t,11.)
    for onset in np.arange(.05,6.6,.47):
        x+=.57*glob(t,.74,15,onset+rnd(.0,.095))
    save('drag',x,loop=True)


if __name__=='__main__':
    ambient()
    for i in range(3):
        save(f'breath{i}',growl(timeline(rnd(1.71,2.25)),'breath'),decay=.19,soft=.624)
        save(f'strike{i}',growl(timeline(rnd(.69,.85)),'strike'),decay=.215,soft=.811)
        for kind in ['palm','step','adhere','peel','claw','pipe','snap','splash','click']:
            if kind=='click' and i:continue
            sound=impact(i,kind)
            end=np.flatnonzero(abs(sound)>.0031)[-1]+2807
            save(kind+str(i),sound[:min(len(sound),end)],soft=.786)
