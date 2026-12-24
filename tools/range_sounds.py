"""Short dry, mono game cues built from CC0 field recordings and synthesis.
Run from the root after combat_sounds.py. Early and late room returns are
computed in Godot so players hear the position of each separate emitter.
"""
from functools import lru_cache
import hashlib
import json
from pathlib import Path
import numpy as np
import soundfile as sf
from scipy import signal
from combat_sounds import OUT, frame, air, modes, fall, env, globules, bite, chips, shot, mechanism, u
from voice_lab import RATE, norm, bpf, save, ease

SOURCES = Path(__file__).parent / 'recordings'
FILES = json.loads((SOURCES / 'sources.json').read_text())
RIM = (1.02, 1.96, 2.99, 3.95, 4.98, 6.)
REPORT = (.12, 1.56, 3.14, 4.88, 6.37, 7.94)
SHORT = (.28,3.54,6.93,16.7,18.69,22.22,27.21,31.22)
HUSK = (6.30,6.59,8.91,11.82,12.14,12.6,13.93,14.92,15.84,15.42)
RATCHET = (5.,6.54,8.48,9.25,12.17,12.88,14.64,16.2,18.22,24.56,24.98,25.81)
AGGREGATE = (.15,1.44,3.22,6.22)


@lru_cache(None)
def source(num):
    fp = SOURCES / f'{num}.mp3'
    assert hashlib.sha256(fp.read_bytes()).hexdigest()==FILES[str(num)]['sha256'], fp
    data,sr=sf.read(fp,always_2d=True)
    data=data.mean(axis=1)
    if sr!=RATE:
        g=np.gcd(sr,RATE)
        data=signal.resample_poly(data,RATE//g,sr//g)
    return data


def part(num,centre,speed,duration,early=.004,gate=.032):
    data=source(num)
    lo=max(0,round(RATE*(centre-gate)))
    hi=min(len(data),round(RATE*(centre+gate)))
    segment=np.abs(data[lo:hi])
    trigger=lo+int(np.argmax(segment>.213*segment.max()))
    t=frame(duration)
    p=trigger+RATE*(t*speed-early)
    y=np.interp(p,np.arange(lo,min(len(data),hi+int(duration*RATE*speed)+1)),data[lo:hi+int(duration*RATE*speed)+1],left=0.,right=0.)
    y-=y.mean()
    return y*ease(t/.0007)*ease((t[-1]-t)/min(.03,duration*.18))


def dry(num,centre,rate,duration,tail,spec,early=.004):
    x=part(num,centre,rate,duration,early)
    x=bpf(x,*spec)
    # Downward expander for the recording's own reflected tail. Keep the
    # attack, then filter the remaining low-pressure front separately.
    t=frame(duration)
    x*=np.exp(-np.maximum(.0,t-early-.009)/tail)
    peak=np.max(np.abs(x))
    return x/max(1.e-7,peak)


def fit(x,size,at=.0):
    y=np.zeros(size)
    delay=round(at*RATE)
    length=min(len(x),size-delay)
    y[delay:delay+length]+=x[:length]
    return y


def discharge(n,big):
    t=frame(.537 if big else .388)
    if big:
        v=u(.849,.971)
        snap=dry(541818,RIM[n],v,t[-1]+1./RATE,.048,(157,13070))
        blast=dry(49512,REPORT[(n+3)%6],v*.981,t[-1]+1./RATE,.089,(44,3880))
        gas=dry(49512,REPORT[n],v*1.126,t[-1]+1./RATE,.021,(1697,12961))
        y=1.15*snap+1.31*blast+.69*gas
        y+=.35*fall(t,316.*v,51.*v,.01)*env(t,.005,.086,.005)
        y+=.72*air(t,42,158)*env(t,.006,.081,.003)
        y+=.347*air(t,182,1540)*env(t,.004,.046)
        y+=.497*air(t,810,5551)*env(t,.0041,.019)
        y+=.236*modes(t,(93,136,217,312,579),.009,.053,v,.116)
        y+=.273*dry(475420,RATCHET[n],v,.537,.013,(787,12600),.026)
    else:
        v=u(.952,1.064)
        snap=dry(377786,SHORT[n],v,.388,.042,(105,10600))
        gas=dry(377786,SHORT[(n+4)%8],v*1.017,.388,.029,(1187,12472))
        y=1.43*snap+.843*gas+.422*fit(shot(),len(t),.003)
        y+=.257*air(t,68,226)*env(t,.004,.057,.003)
        y+=.444*air(t,1727,10751)*env(t,.004,.008)
    # Keep a bright, very short cracking attack and a dynamic low body.
    return .71*np.tanh(1.37*y)+.235*y


def tissue(n,kind):
    t=frame(dict(rend=.558,fracture=.321,strip=.72,spray=.514,pierce=.358,tear=.399,
        socket=.389,plunge=.31,out=.556,cut=.472,pulp=.27)[kind])
    wet=kind in ['spray','pierce','socket','plunge','pulp','out']
    compression=kind in ['pierce','plunge','socket','rend','pulp','fracture']
    pull=kind in ['strip','out','cut','tear']
    speed= u(.53,.731) if wet else u(.699,.889)
    if kind=='pulp':speed=u(1.04,1.36)
    y=np.zeros(len(t))
    centre=HUSK[(n*3+{'strip':1,'fracture':3,'tear':5,'cut':2}.get(kind,0))%len(HUSK)]
    if kind!='spray':
        crack=dry(607909,centre,speed*(.821 if pull else 1.),len(t)/RATE,
                  .146 if pull else .073,(167,11542),.017 if pull else .004)
        y+=crack*(1.213 if kind in ['fracture','strip','rend'] else .649)
    fruit=dry(159669,(.49,.87,1.35,.49)[n],speed*.773,len(t)/RATE,.146,(94,11483),.016 if compression else .009)
    y+=fruit*(.271 if kind=='fracture' else 1.153 if wet else .78)
    if kind in ['socket','pierce','cut','plunge','out','tear','pulp']:
        y+=fit(bite(kind),len(t))*(.391 if kind=='pulp' else .583)
    if compression:
        y+=.54*fall(t,211*speed,76*speed,.014)*env(t,.003,.031,.0018)
        y+=.51*air(t,84,717)*env(t,.003,.033)
    if kind=='fracture':
        y+=.83*fit(chips('crown'),len(t),.001)
        y+=.58*modes(t,(323,489,1623,2616),.007,.019,speed,.189)
    if kind in ['strip','rend','out','tear']:
        # Several irregular failures of the load-bearing fibres. They
        # continue a fraction of a second after the sharp first impulse.
        for j in range(4):
            start=.026+(j+.21)*u(.027,.081)
            x=dry(607909,HUSK[(n*3+j+6)%len(HUSK)],u(.44,1.13),.128,.027,(281,8241))
            y+=fit(x*([.736,.787,.443,.232][j]),len(t),start)
        y+=.673*globules(t,41,.027,.107,.812)
    if kind in ['spray','rend']:
        y+=.74*globules(t,37,.009,.106,.827)
        y+=.447*air(t,750,6557)*env(t,.008,.109,.024)
        y+=.377*air(t,341,1753)*env(t,.014,.187,.055)
    return np.tanh(y*1.19)


def stone(n,kind):
    t=frame(.467)
    v=u(.797,1.153)
    if kind=='chipstone':
        y=dry(843339,AGGREGATE[n],v*1.26,.467,.087,(342,12752))
        y+=.49*air(t,3481,12243)*env(t,.004,.013)
        return np.tanh(y*.913)
    y=dry(321478,.46,v,.467,.071,(134,10120))
    y+=.886*dry(843339,AGGREGATE[n],v*.91,.467,.135,(193,11020),.018)
    y+=1.17*air(t,160,657)*env(t,.004,.041)
    y+=.624*air(t,1634,12420)*env(t,.004,.019)
    for k in range(13):
        dt=u(.012,.261)
        y+=.245*air(t,831,9722)*env(t,dt,u(.002,.013))
    return np.tanh(y*1.041)


def metal(n,kind):
    t=frame(.497)
    index={'unlock':0,'close':2,'ratchet':4,'loadsix':6,'empty':8}[kind]
    y=dry(475420,RATCHET[(index+n)%12],u(.803,1.19),.497,.051,(166,13504))
    for j in range({'ratchet':1,'close':2,'empty':6,'unlock':2,'loadsix':6}[kind]):
        when=.015+j*(.013 if kind!='empty' else .039)*u(.74,1.24)
        y+=fit(dry(475420,RATCHET[(index+j+9+n)%12],u(.87,1.23),.163,.031,(364,11937)),len(t),when)*u(.23,.651)
    if kind not in ['empty','ratchet']:y+=fit(mechanism('lock'),len(t),.018)*.621
    if kind=='ratchet':y*=np.exp(-np.maximum(t-.048,.0)*41.)
    return np.tanh(y*1.24)


def create():
    OUT.mkdir(exist_ok=True,parents=True)
    for i in range(6):
        save(f'discharge{i}',discharge(i,False),-13.715,folder=OUT)
        save(f'magnum{i}',discharge(i,True),-12.5,folder=OUT)
    for i in range(4):
        for kind in ['rend','tear','spray','fracture','strip','socket','pierce','plunge','out','cut','pulp']:
            save(kind+str(i),tissue(i,kind),-16.05,folder=OUT)
        for kind in ['unlock','close','ratchet','loadsix','empty']:
            save(kind+str(i),metal(i,kind),-17.26,folder=OUT)
        for kind in ['chipstone','spall']:
            save(kind+str(i),stone(i,kind),-16.46,folder=OUT)


if __name__=='__main__':
    create()
