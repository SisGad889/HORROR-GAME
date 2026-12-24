"""Short dry interactions for the drainage station. Reflections, distance and
occlusion belong to the same runtime space as the actor and shot impacts."""
import numpy as np
from voice_lab import RATE, ROOT, frame, ease, norm, bpf, save

OUT = ROOT / 'assets/audio/level'
rng = np.random.default_rng(411523)
u = rng.uniform
TAU = np.pi * 2


def air(t, lo, hi):
    return norm(bpf(rng.normal(size=len(t)), lo, hi), -7.5)


def click(t, at, lo, hi, tail=.024, attack=.0008):
    x = t - at
    return air(t, lo, hi) * ease(x/attack) * np.exp(-np.maximum(x,0)/tail)


def thud(t, at, weight=1.):
    return (click(t,at,43,122,.121,.005) + .77*click(t,at+.0019,92,421,.042)
            + .71*click(t,at+.002,291,1864,.016) + .37*click(t,at+.018,608,2962,.019))*weight


def hum(t, freq, amount=.63):
    phase = np.cumsum((freq + .948*air(t,1.67,18.3)) * (TAU/RATE))
    return np.sin(phase)*.71 + amount*np.sin(phase*1.98+.78) + .23*np.sin(phase*2.997+.14)


def swish(t, at, length, lo, hi):
    x = (t-at)/length
    return np.sin(np.clip(x,0.,1.)*np.pi)**1.318 * air(t,lo,hi) * (.79+.311*air(t,7.8,31.))


def gate():
    t = frame(1.87)
    run = ease((t-.026)/.302)*ease((1.684-t)/.448)
    tension = run*(.55*hum(t,56+25*run) + .743*air(t,40,208) + .265*air(t,241,892))
    rattle = 0.
    pos=.071
    while pos<1.6:
        rattle += click(t,pos,95,1347,u(.021,.055))*u(.23,.77)
        pos += u(.043,.083) / (run[min(int(pos*RATE),len(run)-1)]+.472)
    return 1.18*thud(t,.009)+tension+rattle+swish(t,.065,1.58,388,2201)*.208


def clutch():
    t=frame(.574)
    return thud(t,.01)+thud(t,u(.048,.09),.57)+click(t,.046,66,201,.126)+.253*click(t,.109,94,474,.097)


def circuit(bad):
    t=frame(.53)
    x=click(t,.013,366,2448,.042)+.54*click(t,.067,70,513,.035)
    if bad:
        for at in [.051,.184]:
            x+=.356*hum(t,91+15*ease((t-at)/.11))*ease((t-at)/.009)*ease((at+.086-t)/.033)
    else:
        x+=.612*click(t,.143,94,916,.065)+.832*click(t,.137,261,2316,.016)
    return x


def lever():
    t=frame(.94)
    return (.8*click(t,.021,363,1932,.04)+click(t,.086,772,3717,.026)+
            .66*swish(t,.134,.361,204,1204)+thud(t,.467)+thud(t,.494,.712)+
            .481*click(t,.624,291,1489,.039))


def flywheel():
    t=frame(3.716)
    a=ease((t-.077)/1.704)
    k=ease((3.57-t)/1.855)
    motor=(hum(t,28+41*a)+.711*air(t,43,198)+.229*air(t,133,824))*a*k
    return thud(t,.01)+thud(t,.146,.771)+motor+swish(t,.071,1.534,132,1371)*.641


def pocket(heavy):
    t=frame(.679)
    s=swish(t,.09,.397,284,4344)
    if heavy:
        s+=click(t,.012,116,486,.071)+.931*click(t,.063,131,749,.044)
        for i in range(5):
            s+=u(.2,.52)*click(t,u(.022,.242),635,3689,.014)
    else:
        s+=.581*click(t,.017,618,3178,.037)+swish(t,.026,.13,642,2067)
        s+=.49*swish(t,.293,.311,244,1315)
    return s


def dress():
    t=frame(1.456)
    x=swish(t,.011,.647,313,3275)+.47*swish(t,.184,.161,1187,5201)
    for i in range(17):
        x+=click(t,.112+i*.012,725,2381,.009)*u(.35,.68)
    return x+swish(t,.517,.64,256,2713)+.485*click(t,.976,118,608,.068)


def hurt():
    t=frame(.917)
    x=thud(t,.011)+.38*swish(t,.066,.644,133,1884)
    x+=.74*click(t,.057,108,628,.089)
    return x+.311*swish(t,.34,.48,722,2286)


def beat():
    t=frame(.707)
    return click(t,.008,38,81,.116,.018)+.711*click(t,.172,41,97,.077,.013)+.113*click(t,.024,96,152,.131)


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    for label, fn, n, gain in [
        ('read',lambda:circuit(False),2,-20.),('denied',lambda:circuit(True),2,-20.3),
        ('latch',clutch,3,-17.4),('lift',gate,2,-17.1),('lever',lever,2,-18.9),
        ('start',flywheel,1,-17.36),('take',lambda:pocket(False),3,-20.46),
        ('carry',lambda:pocket(True),3,-19.7),('dress',dress,2,-18.286),
        ('injury',hurt,3,-17.12),('pulse',beat,2,-22.63)]:
        for i in range(n):
            save(label+str(i),fn(),gain,.051,OUT)


if __name__ == '__main__':
    main()

