"""Re-voice the crawler from five recordings. Run with --sources DIRECTORY.

44.1 kHz mono dry close-mics. Godot places the chest and the throat in the
room. A recording only provides the excitation, never an ambient loop.
"""
import argparse
import hashlib
from pathlib import Path
import subprocess as sp
import numpy as np
from scipy import signal
from scipy.ndimage import uniform_filter1d, gaussian_filter1d
import pyloudnorm as pyln
import soundfile as sf

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/audio/voice'
RATE=44100
SOURCES={
    'moan':('freesound_community-funny_moaning-101177.mp3','d7128358c681a4fc'),
    'child':('freesound_community-angry-baby-cry-36152.mp3','76c32b6dc8172d36'),
    'deep':('dragon-studio-deep-sea-monster-roar-329857.mp3','a2a83bac76bd1491'),
    'growl':('dragon-studio-monster-growl-382706.mp3','08907498dfeb8cee'),
    'snarl':('dragon-studio-monster-growl-390285.mp3','9c81427103b749bb'),
}
# Distinct vocal gestures. End each before the long reverb in the source.
CRIES=((.127,.864),(1.803,2.947),(3.445,4.658),(4.951,6.39))
sources={}


def amp(db):
    return 10**(db*.05)


def norm(x,target=-18.):
    return x*amp(target)/max(1.e-7,np.sqrt(np.mean(x*x)))


def bpf(x,low,high,n=2):
    return signal.sosfilt(signal.butter(n,[low,high],btype='bandpass',fs=RATE,output='sos'),x)


def ease(x):
    w=np.clip(x,0.,1.)
    return w*w*(3.-2.*w)


def shape(t,*knots):
    at,v=np.asarray(knots).T
    return np.interp(t,at,v)


def frame(seconds):
    return np.arange(round(seconds*RATE),dtype='d')/RATE


def clean(samples,sr,child):
    x=samples.mean(1) if samples.ndim>1 else samples
    x=signal.resample_poly(x,RATE//np.gcd(sr,RATE),sr//np.gcd(sr,RATE))
    x=bpf(x,157. if child else 32.,9550.)
    # Suppress the stationary noise and room tail independently in each
    # critical band. Retain the consonant transients and rasp above 4 kHz.
    f,t,X=signal.stft(x,RATE,nperseg=1536,noverlap=1280)
    power=np.abs(X)**2
    floor=np.quantile(power,.047,axis=1)[:,None]
    env=gaussian_filter1d(power,1.3,1)
    lag=np.pad(env,((0,0),(9,0)))[:,:len(t)]
    direct=np.maximum(.0,env-floor*1.67-lag*(.48 if child else .19))
    ratio=np.sqrt(np.clip(direct/np.maximum(env,1.e-12),.048,1.))
    X*=gaussian_filter1d(ratio,.92,axis=0)
    if child:
        # Keep the cry readable but remove the whistle from the last phrase.
        band=gaussian_filter1d(power,1.83,axis=1)
        local=gaussian_filter1d(band,5.4,axis=0)
        harsh=np.clip((band/(local+1.e-12)-1.9)/6.,0.,1.)
        X*=1.-.55*harsh
    return signal.istft(X,RATE,nperseg=1536,noverlap=1280)[1][:len(x)]


def read_sources(folder):
    for name,(file,sha) in SOURCES.items():
        p=folder/file
        if not hashlib.sha256(p.read_bytes()).hexdigest().startswith(sha):
            raise ValueError(f'Unexpected recording: {p}')
        samples,sr=sf.read(p)
        sources[name]=clean(samples,sr,name=='child')


def part(name,start,end):
    return sources[name][round(start*RATE):round(end*RATE)]


def grain(name,start,end,t,pitch=1.,bend=None,reverse=False):
    """Time-align a natural gesture independently of the vocal register."""
    src=part(name,start,end)
    if reverse:src=src[::-1]
    src=src*ease(np.arange(len(src))/(RATE*.004))*ease(np.arange(len(src))[::-1]/(RATE*.012))
    # Resample first when close to natural speed to preserve sharp attacks.
    if abs(len(src)/len(t)/pitch-1.)<.061:
        y=signal.resample(src,len(t))
    else:
        stretch=len(src)/len(t)
        fx=f'rubberband=tempo={stretch:.7f}:pitch={pitch:.7f}:pitchq=quality:transients=mixed:window=short:detector=soft'
        cmd=['ffmpeg','-nostdin','-v','error','-f','f32le','-ar',str(RATE),'-ac','1','-i','pipe:0','-af',fx,'-f','f32le','pipe:1']
        pad=int(RATE*.067)
        buf=sp.run(cmd,check=True,input=np.pad(src,(0,pad)).astype('<f4').tobytes(),stdout=sp.PIPE).stdout
        y=np.frombuffer(buf,dtype='<f4').astype('d')[:len(t)]
        y=np.pad(y,(0,max(0,len(t)-len(y))))
    if bend is not None:
        curve=np.cumsum(bend)
        y=np.interp((curve-curve[0])*((len(y)-1)/(curve[-1]-curve[0])),np.arange(len(y)),y)
    return y


def jitter(rng,t,hz=27.):
    xp=np.arange(-.075,t[-1]+.151,1./hz)
    return np.interp(t,xp,rng.standard_normal(len(xp)))


def level(x,duration=.025):
    return np.sqrt(np.maximum(1.e-13,uniform_filter1d(x*x,round(duration*RATE))))


def press(x,amount=.51):
    e=level(x)
    return x/np.maximum(e,np.mean(e)*.27)**amount


def save(name,x,lufs=-15.24,release=.024,folder=OUT):
    x=bpf(x,32,14400,2)
    x*=ease(np.arange(len(x))/(RATE*.0017))*ease(np.arange(len(x))[::-1]/(RATE*release))
    meter=pyln.Meter(RATE,block_size=min(.25,len(x)/RATE*.52))
    x=x*amp(lufs-meter.integrated_loudness(x))
    # Transparent soft knee on infrequent peaks. A second ceiling is left
    # for the room and simultaneous transients, not baked into each file.
    threshold=.58
    a=np.abs(x)
    x=np.sign(x)*np.where(a>threshold,threshold+.309*np.tanh((a-threshold)/.309),a)
    x*=min(1.09,amp(lufs-meter.integrated_loudness(x)),.893/np.max(abs(x)))
    assert np.isfinite(x).all()
    sf.write(folder/f'{name}.wav',x,RATE,subtype='PCM_16')
    print(f'{name:17s} {len(x)/RATE:6.3f}s {meter.integrated_loudness(x):6.2f} LUFS pk {np.abs(x).max():.3f}',flush=True)


def throat(child,low,air,rng,t,openness):
    # The low glottal pulse roughens the upper register. Cross-excitation
    # follows the cry's vowels, with an independent breath and no hard gate.
    fold=np.tanh(norm(bpf(low,53,136),-1.6))
    pressure=level(child,.021)
    language=np.clip(pressure/np.quantile(pressure,.81),.0,1.3)
    chest=press(low)*(.53+.47*language)
    rough=bpf(norm(child,-8.)*fold,180,5100)
    x=norm(press(child),-17.8)+norm(rough,-24.4)*openness+norm(chest,-19.7)
    cavity=np.tanh(x*2.15+.073*fold)
    shadow=np.tanh(x*2.15-.073*fold)
    y=.48*(cavity+shadow)
    # A short throat path with a moving larynx. Long reflections belong
    # to the room solver, so this layer ends with the mouth closing.
    length=.0017+.00042*openness+.000043*jitter(rng,t)
    delayed=np.interp(t-length,t,y,left=0.)
    y=y+.213*delayed
    y+=norm(bpf(air,1130,6720),-32.)*(.22+.78*language)
    return norm(y)


def call(i,kind):
    long=kind!='yelp'
    reply=kind=='answer'
    rng=np.random.default_rng(i+{'roar':414,'answer':734,'yelp':123}[kind])
    t=frame(1.217 if long else .677)
    u=t/t[-1]
    phrase={'roar':[3,1,2,3,1,0],'answer':[1,3,3,2,3,1],'yelp':[0,2,1,3,0,1]}[kind][i]
    a,b=CRIES[phrase]
    a+=rng.uniform(-.015,.016)
    if not long:b=a+min(b-a,rng.uniform(.602,.792))
    pitch=([.697,.806,.823,.609,.733,.769] if long else [.773,.787,.718,.76,.814,.68])[i]
    if reply:pitch*=1.028
    # Uneven pressure, an abrupt pitch break, a fading whistle on release.
    d=rng.uniform(.42,.695)
    rise=rng.uniform(1.07,1.14) if reply else rng.uniform(.98,1.09)
    bend=shape(u,(0,.827),(.076,1.),(.31,rise),(d-.064,1.071),(d,.932),
               (d+.046,1.039),(.843,1.031),(1.,.684))
    bend+=.028*jitter(rng,t,18.)+.012*np.sin(2*np.pi*t*13.47)
    child=grain('child',a,b,t,pitch,bend)
    lower=grain('child',a,b,t,pitch*.494,bend+.014*jitter(rng,t,10.))
    source=grain('child',a,b,t,.948,bend+.027*jitter(rng,t))
    raw=norm(press(child,.28),-15.)+norm(press(lower),-18.2)
    raw+=norm(bpf(source,311,6230),-24.8)*(.74+.32*np.cos(u*8.46))
    at=rng.uniform(.446,.934) if long else rng.uniform(.28,.64)
    g=grain('growl',at,at+1.462*t[-1],t,rng.uniform(.751,.971),bend**.65)
    a=rng.uniform(1.876,2.139) if long else rng.uniform(2.813,3.226)
    abyss=grain('deep',a,a+1.238*t[-1],t,rng.uniform(.699,.915),bend**.46)
    base=grain('deep',rng.uniform(4.038,4.496),5.829,t,rng.uniform(.83,1.013),bend**.6)
    kick=grain('snarl',.088,.724 if long else .685,t,.881,bend)
    rasp=norm(bpf(g,64,3150),-14.9)+norm(abyss,-15.6)*ease((u+.03)/.43)
    rasp+=norm(bpf(kick,132,4618),-17.5)*np.exp(-u*3.47)
    shape_=shape(u,(.0,.07),(.053,.918),(.146,.96),(.29,.874),(d-.038,1.),
                 (d,.73 if long else .87),(d+.116,1.064),(.83,.927),(.944,.563),(1.,.0))
    open_=shape_*ease(t/.017)
    vent=.956+.067*np.sin(2*np.pi*t*(13.8 if reply else 12.31))+.038*jitter(rng,t,54.)
    breath=norm(bpf(g,1290,8350),-15.)+norm(bpf(child,1330,8100),-18.)
    mouth=throat(raw,rasp,breath,rng,t,open_)
    # Let the pitched distress show above the lower throat at the peak.
    mouth+=norm(press(bpf(child,298,4230),.24),-24.1)*open_
    mouth+=norm(bpf(abyss,87,480),-29.)*ease((u-.56)/.313)
    # Keep the second set of folds audible behind the high cry. Their
    # pressure is irregular and follows the original animal attack, then
    # the low bellow takes over as the higher register runs out of air.
    grind=norm(bpf(g,119,1350),-16.7)+norm(bpf(kick,382,3380),-19.8)*np.exp(-1.58*u)
    grind+=norm(bpf(abyss,147,1670),-20.4)*ease(u/.46)
    rasping=np.tanh(grind*2.52)
    pulse=1.+.139*jitter(rng,t,29.)+.074*np.sin(2*np.pi*(37.-i*.63)*t)
    mouth+=norm(bpf(rasping,136,3530),-18.2)*pulse*(.81+.28*ease(u/.26))
    mouth+=norm(bpf(press(g,.27),1343,4913),-25.7)*open_
    mouth=bpf(mouth,97,9020)
    chest=norm(press(bpf(base,37,206),.33),-17.5)+norm(bpf(g,54,277),-15.6)
    chest+=norm(bpf(abyss,114,687),-19.1)*open_
    chest+=norm(bpf(press(kick,.21),61,259),-19.7)*np.exp(-2.1*u)
    # A sixth-to-a-fifth slide in the exhausted lower fold. Let the
    # recorded downward inflection come through as the high cry breaks.
    if long:
        a,b=((.485,1.58),(2.382,3.737))[(i+int(reply))%2]
        moan=grain('moan',a,b,t,.826+.033*(i%4),1.01-.073*u+.014*jitter(rng,t))
        tail=ease((u-.29)/.433)
        chest+=norm(bpf(moan,62,455),-13.2)*tail
        mouth+=norm(bpf(moan,209,4129),-22.1)*tail
    chest=np.tanh(chest*1.93)*ease(t/.024)*ease((1.-u)/.14)
    save(kind+str(i),mouth*open_*vent,-13.7 if long else -14.3)
    save(kind+'_chest'+str(i),chest*(.31+.69*shape_),-15.6)


def intake(i,sharp):
    rng=np.random.default_rng(i+(581 if sharp else 612))
    t=frame(.195 if sharp else .266)
    u=t/t[-1]
    # The gap is a caught, rising inhale, not a second sustained vowel.
    a,b=[(.697,.99),(2.386,2.668),(4.302,4.623),(6.09,6.369)][i]
    pressure=shape(u,(0.,0.),(.043,.58),(.21,.98),(.44,.67),(.61,1.),(.78,.773),(1.,.0))
    sob=grain('child',a,b,t,.62+i*.054,.75+.44*u+.018*jitter(rng,t,61.),True)
    dry=grain('snarl',.664+.017*i,1.052+.012*i,t,1.15,None,True)
    inrush=norm(bpf(dry,310,8200),-16.)+norm(bpf(rng.normal(size=len(t)),1370,4220),-20.)
    strain=grain('growl',.17,.515,t,.79,.719+u*.318)
    x=norm(bpf(press(sob),312,4510),-15.4 if sharp else -19.2)+inrush+norm(bpf(strain,62,381),-16.)
    save(('gasp' if sharp else 'inrush')+str(i),np.tanh(x*1.48)*pressure,-16.3 if sharp else -18.,.016)


def gesture(i,kind):
    rng=np.random.default_rng(6000+189*list(GESTURES).index(kind)+i)
    length,pitch,cry,level_db=GESTURES[kind]
    t=frame(length*rng.uniform(.916,1.093))
    u=t/t[-1]
    bark=kind in ('bark','strike')
    attack=.007 if bark else .044
    pat=shape(u,(.0,.0),(.09,1.),(.245,.855),(.432,.937),(.66,.667),(.89,.38),(1.,.0))
    bend=shape(u,(.0,.826),(.183,1.123),(.54,1.01),(.743,.91),(1.,.664))+.023*jitter(rng,t,26.)
    start,end=CRIES[[0,1,2,3][i]]
    end=min(end,start+length*1.19)
    if kind=='breath':
        start,end=[(.718,1.32),(2.178,2.981),(3.586,4.549),(5.647,6.402)][i]
        pat=shape(u,(0.,0.),(.12,.821),(.211,1.),(.466,.86),(.781,.5),(1.,.0))
    if kind=='sob':
        start,end=CRIES[[2,0,1,3][i]]
        pat=shape(u,(0.,0.),(.17,.883),(.38,.57),(.646,.96),(.771,.745),(1.,.0))
    if kind in ('heave','spew'):
        pat=pat*(.641+.358*np.sin(u*np.pi*(6.78 if kind=='heave' else 5.7)))
        if kind=='spew':pat+=.176
    child=grain('child',start,end,t,pitch,bend)
    lo=grain('child',start,end,t,pitch*.546,bend+.013*jitter(rng,t,13.))
    a=.081+i*.035
    wet=grain('snarl',a,min(a+t[-1]*1.18,1.124),t,rng.uniform(.812,1.12),bend)
    b=.492+(.233 if bark else .293)*i
    g=grain('growl',b,b+length,t,rng.uniform(.736,1.11),bend)
    low=norm(bpf(wet,48,6013),-16.)+norm(bpf(g,38,1726),-17.7)
    high=norm(press(child),-15.8)+norm(lo,-20.3)
    mix=throat(high,low,wet,rng,t,pat)
    x=norm(mix,-18.)*cry+norm(press(low),-16.5)*(1.26-.539*cry)
    if bark:
        x+=norm(bpf(wet,163,3053),-17.4)*np.exp(-1.9*u)
        x+=norm(bpf(g,97,1171),-18.3)*(.72+.26*pat)
        level_db+=.62
    if kind=='breath':
        x+=norm(bpf(press(wet),332,3960),-15.7)
        x+=norm(bpf(rng.normal(size=len(t)),391,2635),-19.5)
        x=bpf(x,52,4530)
    save(kind+str(i),np.tanh(x*1.47)*pat*ease(t/attack)*ease((1.-u)/.126),level_db)


GESTURES={'bark':(.346,.718,1.,-15.9),'strike':(.432,.642,.896,-15.3),
          'sob':(.921,.759,1.53,-16.4),'breath':(.697,.563,.597,-17.5),
          'heave':(.506,.535,.628,-17.7),'spew':(.641,.571,.772,-17.2)}


def moaning(i):
    rng=np.random.default_rng(27808+i)
    a,b=[(.467,1.614),(2.368,3.744),(.479,1.582),(2.395,3.741)][i]
    t=frame([1.345,1.64,1.191,1.456][i])
    u=t/t[-1]
    pressure=shape(u,(0.,0.),(.079,.91),(.258,.79),(.47,1.),(.64,.74),(.799,.81),(.956,.198),(1.,.0))
    bend=1.054-.126*u+.024*jitter(rng,t,12.)+.013*np.sin(2*np.pi*t*14.756)
    lower=grain('moan',a,b,t,[.842,.758,.896,.816][i],bend)
    # Keep one original register quite near the source. Its higher vowels
    # are still present on small speakers when the low fundamental is lost.
    upper=grain('moan',a,b,t,[1.014,.943,1.022,.969][i],bend+.011*jitter(rng,t,15.))
    sob=grain('child',*CRIES[[2,1,0,3][i]],t,.578+.027*i,bend)
    snarl=grain('growl',.541+i*.094,1.864+i*.128,t,.78,bend**.81)
    air=grain('moan',1.597,2.351,t,1.11,bend)
    y=norm(press(lower,.4),-15.)+norm(bpf(upper,141,3567),-18.7)
    folds=np.tanh(norm(bpf(snarl,54,143),.0))
    y=y*(1.+.179*folds)
    ghost=norm(bpf(press(sob),247,4312),-25.4)*(.57+.524*ease((u-.18)/.5))
    air=norm(bpf(air,521,4178),-32.5)
    y+=ghost+norm(bpf(snarl,96,3016),-25.)*(1.-.56*u)+air
    y=norm(np.tanh(y*2.045))*pressure
    save('moan'+str(i),y,-16.3,release=.043)
    t=frame([.641,.789,.739,.672][i])
    u=t/t[-1]
    # The short release is cut from the sigh and noise between phrases.
    sigh=grain('moan',b-.664,b,t,.873,1.14-.368*u+.023*jitter(rng,t,21.))
    sub=grain('deep',4.779,5.818,t,.799,1.082-.173*u)
    child=grain('child',*CRIES[(i+1)%4],t,.563,1.147-.214*u)
    y=norm(press(sigh),-15.6)+norm(sub,-21.6)+norm(bpf(child,288,2851),-26.1)
    y*=ease(t/.073)*ease((1.-u)/.557)*np.exp(-u*.54)
    save('release'+str(i),y,-17.4,release=.039)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sources',type=Path,default=Path.home()/'Downloads')
    args=parser.parse_args()
    OUT.mkdir(exist_ok=True,parents=True)
    read_sources(args.sources)
    for i in range(6):
        for kind in ['roar','answer','yelp']:call(i,kind)
        if i<4:
            moaning(i)
            for sharp in [True,False]:intake(i,sharp)
            for kind in GESTURES:gesture(i,kind)


if __name__=='__main__':main()
