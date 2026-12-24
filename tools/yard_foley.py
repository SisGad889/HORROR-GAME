"""Dry material responses. Placement and early reflections run in Godot."""
import numpy as np
from voice_lab import RATE,ROOT,frame,ease,norm,bpf,save,level,jitter
import soundfile as sf

OUT=ROOT/'assets/audio/foley'
rng=np.random.default_rng(74489611)
u=rng.uniform


def impulse(t,start,decay,rise=.00048):
    x=np.maximum(.0,t-start)
    return ease(x/rise)*np.exp(-x/decay)


def noise(t,f1,f2):
    return norm(bpf(rng.normal(size=len(t)),f1,f2),-7.6)


def ring(t,bank,decay,drift,offset=0.,scale=1.):
    y=np.zeros_like(t)
    age=np.maximum(0.,t-offset)
    for i,fr in enumerate(bank):
        f=fr*scale*u(.982,1.022)
        # A loose board, nail or fragment loses its treble to the floor
        # quickly. Long, fixed upper partials would sound like chimes.
        tau=min(decay*(1.-.633*i/len(bank)),.006+.064/(1.+(f/171.)**2))*u(.78,1.19)
        bend=.075+drift
        phase=2.*np.pi*f*(age+bend*.009*(1.-np.exp(-age/.009)))+u(-.35,.35)
        y+=np.sin(phase)*impulse(t,offset,tau)*u(.65,1.31)/(1.+.267*i)
    return y


def press(x):
    return np.tanh(x*1.41)


def screed(t,i):
    # Pressure wave in the slab, then the short tick of dry aggregate.
    y=noise(t,47,193)*impulse(t,.001,.047,.0013)
    y+=.577*noise(t,240,1360)*impulse(t,.0,.013)
    y+=.633*noise(t,784,6140)*impulse(t,.0,.00591)
    y+=.295*ring(t,[71,142,234,417,690],.061,.12,scale=u(.92,1.084))
    for k in range(7+i):
        dt=rng.exponential(.053)
        y+=u(.044,.211)*noise(t,2100,7600)*impulse(t,dt,u(.001,.009))
    return y


def splinters(t,amount):
    x=np.zeros_like(t)
    rasp=noise(t,807,6841)
    for k in range(amount):
        dt=rng.exponential(.074)
        x+=u(.28,.92)*rasp*impulse(t,dt,u(.002,.016),.00026)
        x+=.162*ring(t,[744,1154,2057,4417],u(.007,.032),.037,dt,u(.74,1.63))
    return x


def body(i):
    t=frame(.496)
    pitch=[.843,1.17,.958,1.329][i]
    wood=ring(t,[128,233,441,782,971,1747,2616,4639],.073,.04,scale=pitch)
    wood+=1.12*noise(t,128,1546)*impulse(t,.0,.036)+.59*noise(t,982,4195)*impulse(t,.002,.012)
    wood+=.39*ring(t,[317.,721.,1672.],.037,.091,u(.008,.023),pitch*1.16)
    save('wood'+str(i),press(wood*.458),-16.2,folder=OUT)
    end=.632*wood+.94*noise(t,2641,9546)*impulse(t,.0,.006)
    end+=.587*ring(t,[389,1273,3116,4179],.039,.014,scale=pitch)
    save('endgrain'+str(i),press(end*.39),-17.35,folder=OUT)
    save('concrete'+str(i),press(screed(t,i)*.809),-17.78,folder=OUT)
    t=frame(.682)
    nails=ring(t,[1744,2477,3361,5576],.048,.0,.026,scale=pitch)
    rip=.632*ring(t,[129,278,357,747,1689,2854],.093,.261,scale=pitch)
    rip+=.249*nails+splinters(t,16+i)
    rip+=.41*ring(t,[133,187,361,627],.069,.026,u(.074,.131),pitch)
    save('splinter'+str(i),press(rip*.462),-14.9,folder=OUT)
    block=noise(t,116,1006)*impulse(t,.001,.029)
    block+=.57*noise(t,1926,7342)*impulse(t,.0,.0078)
    block+=.366*ring(t,[318,857,2344,3851],.049,.011,scale=pitch)
    block+=splinters(t,9)*.171
    save('rock'+str(i),press(block*.715),-18.3,folder=OUT)
    # Thin, already-buckled sheet. Mode frequencies plummet as the shell
    # deforms. Keep the low air pulse and the small surface chatter separate
    # from the concrete impulse and from the room response.
    t=frame(.579)
    metal=[.955,1.078,1.133,.868][i]
    def shell(at,freq,tau,depth):
        x=np.maximum(.0,t-at)
        hz=freq*metal*(1.+jitter(rng,t,96.)*.106)
        hz*=.57+depth*np.exp(-x/.025)+.313*np.exp(-x/.083)
        phase=np.cumsum(hz)*2*np.pi/RATE
        return np.sin(phase-phase[round(at*RATE)])*impulse(t,at,tau,.0017)
    def crumple(at):
        delay=at+u(.003,.012)
        x=.55*shell(at,u(112,164),.019,.761)
        x+=.62*noise(t,175,1486)*impulse(t,at,.0136)
        x+=.39*noise(t,631,3610)*impulse(t,at,.004)
        x+=.315*shell(delay,u(228,385),.011,.486)
        x+=.389*noise(t,295,2502)*impulse(t,delay,.013)
        return x
    # Real rebounces are scheduled by contacts, never baked into the take.
    air=.721*shell(.0011,83,.056,.654)+.445*shell(.003,133,.033,.458)
    air+=.937*noise(t,51,207)*impulse(t,.0009,.057,.0023)
    wall=.817*noise(t,111,743)*impulse(t,.0,.029)
    wall+=.348*noise(t,451,1934)*impulse(t,.003,.021)
    wall+=.399*noise(t,1203,4220)*impulse(t,.0,.0063)
    wall+=.62*crumple(u(.003,.011))+.24*crumple(u(.019,.032))
    save('drum'+str(i),press((air+.789*wall)*.642),-16.9,folder=OUT)
    rim=.559*air+.824*wall+.781*crumple(.002)
    rim+=.32*shell(.002,394,.013,.585)+.471*noise(t,1602,5843)*impulse(t,.001,.005)
    rim+=.13*noise(t,1753,6391)*impulse(t,.011,.029)
    save('rim'+str(i),press(rim*.61),-17.8,folder=OUT)
    crease=.567*shell(.006,134,.033,.627)+.814*crumple(.004)
    dust=noise(t,273,1840)
    for k in range(13+i):
        start=min(.215,u(.009,.049)+rng.exponential(.043))
        level_=u(.104,.615)*np.exp(-start*5.)
        crease+=level_*(crumple(start)+.164*dust*impulse(t,start,u(.011,.036)))
    crease+=.233*noise(t,86,392)*impulse(t,.016,.063,.023)
    save('dent'+str(i),press(crease*.684),-17.76,folder=OUT)
    t=frame(.278)
    rattle=.41*ring(t,[479,1082,2147,3383,6431],.009,.12,scale=metal)
    rattle+=dust[:len(t)]*impulse(t,.0,.011)+.69*wall[:len(t)]*impulse(t,.0,.026)
    rattle+=.173*dust[:len(t)]*impulse(t,.009,.038,.007)
    for _ in range(4):
        rattle+=.195*ring(t,[1164,3089,5647],.006,.17,rng.exponential(.008),scale=metal)
    save('nail'+str(i),press(rattle*.71),-21.2,folder=OUT)


def folds():
    # Several folds unzip in quick succession. The final rim striking the
    # floor has its own sound, triggered at the end of actual compression.
    for i, length in enumerate([.143, .161, .119, .137]):
        t=frame(.347)
        air=noise(t,47,218)*impulse(t,.001,.083,.012)
        shear=noise(t,276,2541)
        grit=noise(t,1543,8226)
        rip=noise(t,104,731)
        wall=np.zeros_like(t)
        for k,pos in enumerate([.02,.16,.28,.53,.74,.91]):
            at=(pos+u(-.011,.023))*length
            tau=u(.008,.025)
            age=np.maximum(0.,t-at)
            # The local flexural mode relaxes as the hoop gives way.
            freq=u(214,441)
            phase=2.*np.pi*freq*(.46*age+.0067*(1.-np.exp(-age/.0081)))
            snap=.435*np.sin(phase)+.582*shear+.396*rip
            wall+=snap*impulse(t,at,tau)*u(.75,1.19)
            for _ in range(3+i):
                a=at+u(.0007,.021)
                wall+=(.494*grit+.441*shear)*impulse(t,a,u(.001,.007),.00016)*u(.217,.859)
        x=press((.852*air+wall)*.909)
        save('fold'+str(i),x,-16.3,folder=OUT)


def drag():
    t=frame(2.153)
    grit=noise(t,73,429)*.717+noise(t,1225,5288)*.21
    dust=noise(t,2641,9438)
    bumps=np.zeros_like(t)
    for _ in range(661):
        dt=u(0,t[-1])
        bumps+=u(.04,1.14)*impulse(t,dt,u(.001,.008),.00031)
    for kind in ['rolling','scraping']:
        if kind=='rolling':
            x=noise(t,47,167)+.472*grit*bumps+.071*dust*bumps
            x+=.283*noise(t,218,341)*(.23+.771*np.abs(jitter(rng,t,17)))
        else:
            x=.85*grit+.29*noise(t,493,1641)*bumps+.157*dust*bumps
            x*=.32+np.maximum(0.,jitter(rng,t,78.))*.61
        # Periodic crossfade, no click or regular impact in the loop.
        span=round(RATE*.106)
        fade=.5-.5*np.cos(np.arange(span)*np.pi/span)
        x[:span]=np.sqrt(fade)*x[:span]+np.sqrt(1.-fade)*x[-span:]
        x=norm(x[:-span],-18.6)
        sf.write(OUT/(kind+'.wav'),x/max(1.,np.max(np.abs(x))*1.12),RATE,subtype='PCM_16')


def contact(i):
    # Skin contacts the floor first. The shoulder catches up as the pad
    # compresses, then the load spreads into the slab beneath the hand.
    t=frame(.431)
    lag=u(.011,.026)
    age=np.maximum(0.,t-lag)
    speed=u(.88,1.12)
    phase=2.*np.pi*speed*(51.*age+1.31*(1.-np.exp(-age/.017)))
    pad=.71*noise(t,87,269)*impulse(t,.001,.031,.0016)
    pad+=.56*noise(t,279,1038)*impulse(t,.0,.013)
    pad+=.19*noise(t,930,3145)*impulse(t,.0,.006)
    load=(.85*np.sin(phase)+.28*np.sin(2.07*phase))*impulse(t,lag,.068,.0043)
    load+=1.02*noise(t,42,99)*impulse(t,lag,.091,.0052)
    load+=.64*noise(t,104,219)*impulse(t,.008,.047,.0031)
    save('weight'+str(i),press(.88*load+pad),-18.7,folder=OUT)

    # The wall fractures at the point of contact. Dry grains dribble off
    # after the low, broad impact. No baked room reflections.
    t=frame(.564)
    age=np.maximum(0.,t-.013)
    flex=2.*np.pi*speed*(57.*age+1.63*(1.-np.exp(-age/.031)))
    wall=.98*noise(t,51,152)*impulse(t,.008,.096,.0037)
    wall+=.56*np.sin(flex)*impulse(t,.013,.082,.005)
    wall+=noise(t,137,383)*impulse(t,.001,.051,.0014)
    wall+=.72*noise(t,286,1789)*impulse(t,.0,.021)
    wall+=.59*noise(t,1143,7480)*impulse(t,.001,.006)
    grit=noise(t,561,5182)
    sand=noise(t,3187,9274)
    for _ in range(38+i):
        start=.014+rng.exponential(.067)
        amount=u(.071,.376)*np.exp(-start*4.3)
        wall+=amount*(grit+u(.18,.67)*sand)*impulse(t,start,u(.001,.008),.00013)
    wall+=.31*grit*impulse(t,.043,.081,.017)
    save('wall'+str(i),press(wall),-17.3,folder=OUT)

    # A palm shears over the floor and grabs as the shoulder comes down.
    stop=u(.088,.171)
    slide=1.-ease(t/stop)
    rub=noise(t,201,1387)+.42*noise(t,1727,6017)
    rub*=.16+.63*np.abs(jitter(rng,t,117))
    slip=rub*slide*ease(t/.018)
    slip+=.83*noise(t,67,374)*impulse(t,.006,.083,.012)
    slip+=.67*screed(t,i)*impulse(t,.0,.07)
    slip+=1.06*noise(t,57,152)*impulse(t,stop,.075,.007)
    slip+=.46*grit*impulse(t,stop,.021,.002)
    save('skid'+str(i),press(slip),-17.9,folder=OUT)


if __name__=='__main__':
    OUT.mkdir(exist_ok=True,parents=True)
    for i in range(4):body(i)
    drag()
    folds()
    for i in range(4):contact(i)
