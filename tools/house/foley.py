#!/usr/bin/env python3
"""Render dry mono emitters for Entrance 3. All room response is in-game."""

from pathlib import Path

import numpy as np
from scipy import signal
from scipy.interpolate import CubicSpline
import soundfile as sf

OUT = Path(__file__).resolve().parents[2] / "level" / "house" / "foley"
FS = 44100
TAU = np.pi * 2
RNG = np.random.default_rng(283007)
pick = RNG.uniform


def seconds(duration):
    return np.arange(round(duration * FS)) / FS


def rms(x):
    return np.sqrt(np.mean(x * x))


def noise(t, low, high):
    sos = signal.butter(2, (low, high), btype="bandpass", fs=FS, output="sos")
    y = signal.sosfilt(sos, RNG.standard_normal(t.size + 700))[700:]
    return y / rms(y)


def sway(t, rate):
    """Band-limited irregular movement of air, tension, or pressure."""
    samples = np.arange(-2, t[-1] * rate + 3)
    p = pick(-1, 1, samples.size)
    return CubicSpline(samples / rate, p)(t)


def osc(t, freq, offset=0):
    if np.ndim(freq):
        return np.sin((TAU / FS) * np.cumsum(freq) + offset)
    return np.sin((TAU * freq) * t + offset)


def decay(t, tail, attack=.00074):
    return np.exp(-t / tail) * -np.expm1(-t / attack)


def arch(t, shift=0.0, end=1.0, power=1.0):
    return np.sin(np.pi * np.clip((t / t[-1] - shift) / (end - shift), 0, 1)) ** power


def modes(t, partials, pitch=1., attack=.0007):
    y = np.zeros_like(t)
    for freq, amplitude, tau in partials:
        y += (amplitude * decay(t, tau / pitch**.46, attack)
              * osc(t, freq * pitch, pick(-.7, .7)))
    return y


def layer(y, x, at, level):
    start = round(at * FS)
    n = min(y.size - start, x.size)
    if n > 0:
        y[start:start + n] += level * x[:n]


def snap(width=.008, low=1300, high=8200):
    t = seconds(width * 6)
    return noise(t, low, high) * decay(t, width, .00024)


WOOD = [(77, .97, .076), (124, .78, .061), (182, .66, .048), (235, .38, .043),
        (323, .18, .026), (428, .26, .022), (630, .18, .016), (1297, .16, .011)]
IRON = [(98, .92, .089), (161, .72, .077), (288, .56, .068), (493, .53, .048),
        (733, .37, .042), (1082, .34, .028), (1656, .28, .023), (3169, .18, .014)]
POT = [(351, .47, .039), (672, .37, .041), (1257, .66, .038), (1921, .41, .049),
       (3391, .39, .027), (3591, .18, .019), (4815, .15, .014), (7294, .11, .01)]
BEARING = [(161, .91, .017), (362, .55, .013), (791, .6, .018), (1219, .68, .01),
           (1897, .51, .013), (2631, .43, .009), (4951, .28, .005)]


def knock(body, pitch, strength=1):
    length = max(p[2] for p in body)
    t = seconds(5.8 * length / pitch**.46)
    y = modes(t, body, pitch)
    y += .72 * noise(t, 103, 719) * decay(t, .26 * length)
    y += .33 * noise(t, 951, 6517) * decay(t, .13 * length, .00017)
    return strength * y


def hit(wood):
    t = seconds(pick(.58, .73))
    y = np.zeros_like(t)
    pitch = pick(.88, 1.15)
    shape = WOOD if wood else IRON
    layer(y, snap(.009, 350, 3670), .0, .48)
    layer(y, knock(shape, pitch), .005, 1.)
    # Pressure transient in the return pipe, or the hollow panel buckling.
    y += osc(t, pitch * ((55 if wood else 67) + 32 * np.exp(-t / .011))) * decay(t, .081, .006)
    y += .38 * noise(t, 53, 203) * decay(t, .078, .008)
    recoil = pick(.046, .124)
    layer(y, knock(shape, pitch * .96), recoil, pick(.14, .32))
    layer(y, knock(BEARING, pick(.65, 1.12)), recoil + pick(.012, .044), .17)
    if not wood:
        layer(y, knock(IRON, pitch * .79), recoil * 2.21, .10)
    return y


def friction(wheel):
    t = seconds(pick(.82, 1.13) if wheel else pick(.59, .93))
    # Oscillation of a hinge under changing load, coupled to noisy stick-slip.
    load = arch(t, .012, .97, .72) * (1. + .39 * sway(t, 6))
    strain = sway(t, 4)
    freq = (pick(142, 189) if wheel else pick(168, 267)) * (
        1. + .136 * strain + .124 * load + .03 * sway(t, 36) + .019 * sway(t, 168))
    phase = (TAU / FS) * np.cumsum(freq)
    y = sum(volume * np.sin(n * phase + pick(0, TAU))
            for n, volume in [(1, .7), (2, .43), (3, .73), (4, .46), (6, .28), (9, .17)])
    y *= (.46 + .50 * sway(t, 9)).clip(.0) * (.79 + .24 * sway(t, 84))
    speed = (26 + 11 * strain + 6 * sway(t, 44)).clip(4)
    grain = (.5 + .5 * osc(t, speed)) ** 5
    y += (.17 + .53 * grain) * noise(t, 185, 1320)
    y += (.18 if wheel else .062) * noise(t, 1784, 6303) * (.6 + .4 * grain)
    y *= load
    for at in np.flatnonzero((grain[1:] >= .67) & (grain[:-1] < .67)):
        layer(y, knock(BEARING, pick(.48, .85)), t[at], pick(.05, .26) * load[at])
    layer(y, knock(BEARING, .64), 0, .29)
    layer(y, knock(IRON if wheel else WOOD, .82), t[-1] * .861, .28)
    if wheel:
        # A wheel emits five friction events over a 2.42 second stroke.
        n = round(.431 * FS)
        return y[(len(y)-n)//2:(len(y)-n)//2+n] * arch(t[:n], power=.48)
    return y


def shutter():
    t = seconds(pick(1.42, 1.65))
    speed = arch(t, .047, .786, .4)
    y = speed * (.76 * noise(t, 87, 332) + .27 * noise(t, 489, 1318)
                 + .09 * noise(t, 1709, 4407)) * (1 + .21 * sway(t, 23))
    y += speed * osc(t, 144 + 103 * speed + 16 * sway(t, 16)) * .39
    layer(y, knock(IRON, .74), .005, 1.36)
    # Roller contacts quicken together as the gate starts to slide.
    at = .082
    while at < t[-1] * .77:
        layer(y, knock(BEARING, pick(.65, 1.19)), at, pick(.32, .82))
        at += pick(.030, .047) / max(.30, speed[round(at * FS)])
    layer(y, knock(IRON, .71), t[-1] * .767, 1.82)
    layer(y, knock(IRON, .83), t[-1] * .826, .64)
    layer(y, knock(BEARING, .9), t[-1] * .867, .39)
    return y


def bell():
    # A 50 Hz vibrating striker on a small overpainted domestic buzzer.
    t = seconds(.88)
    contact = (t > .021) & (t < .61)
    y = .095 * (osc(t, 100.) + .3 * osc(t, 203)) * contact
    tongue = [(248, .29, .034), (768, .58, .026), (1073, .51, .042),
              (1107, .34, .046), (2087, .52, .028), (3376, .22, .018)]
    layer(y, knock(BEARING, .97), 0, .49)
    for at in np.arange(.023, .615, .02):
        if .24 < at < .292:
            continue
        blow = modes(seconds(.226), tongue, pick(.996, 1.004), .00025)
        layer(y, blow, at + pick(0, .002), pick(.32, .60))
        layer(y, snap(.004, 781, 4000), at, .25)
    layer(y, knock(BEARING, .71), .617, .51)
    return y


def porcelain(breaking):
    t = seconds(1.08 if breaking else .47)
    y = np.zeros_like(t)
    layer(y, knock(WOOD, 1.39), 0., .54 if breaking else .2)
    layer(y, knock(POT, pick(.64, .83)), .002, 1.)
    if not breaking:
        layer(y, knock(POT, pick(.84, .93)), pick(.042, .114), .45)
        layer(y, knock(POT, 1.16), pick(.137, .192), .17)
        return y
    layer(y, snap(.037, 2100, 12800), .011, .92)
    layer(y, snap(.082, 222, 1253), .018, .48)
    # Each shard keeps its own pitch while its bounces decay.
    for _ in range(13):
        at = pick(.021, .162)
        frequency = pick(.87, 1.79)
        lag = pick(.066, .32)
        level = pick(.29, .69)
        while level > .037 and at < .96:
            layer(y, knock(POT, frequency), at, level)
            at += lag
            lag *= pick(.46, .74)
            level *= pick(.36, .62)
    return y


def bubble(depth=1):
    t = seconds(pick(.039, .083))
    start = pick(620, 2240) / depth
    return (osc(t, start * (1 + pick(.033, .25) * t / t[-1]))
            * decay(t, pick(.0045, .013), .00085))


def drip(enamel):
    t = seconds(pick(.334, .486))
    y = .41 * decay(t, .016) * noise(t, 134, 2413)
    layer(y, snap(.006, 2173, 11813), 0, .34)
    if enamel:
        layer(y, knock(POT, pick(.398, .553)), .002, .67)
        layer(y, knock(IRON, .91), .004, .31)
    else:
        layer(y, bubble(1.18), pick(.007, .021), .93)
        layer(y, bubble(1.35), pick(.041, .082), .27)
    for _ in range(5):
        at = pick(.014, .167)
        layer(y, snap(.008, 1167, 6730), at, .21 * np.exp(-at / .08))
        layer(y, bubble(.85), at + .003, .13 * np.exp(-at / .08))
    return y


def rustle():
    t = seconds(pick(.64, 1.1))
    pressure = arch(t, .01, .93, .6) * (1 + .76 * sway(t, 5))
    y = (.53 * noise(t, 180, 875) + .46 * noise(t, 1130, 3142)
         + .24 * noise(t, 4583, 10418) * (1 + .89 * sway(t, 18)))
    y *= pressure * (.8 + .29 * sway(t, 25) + .21 * sway(t, 104))
    for _ in range(37):
        at = RNG.integers(len(t))
        layer(y, snap(pick(.002, .017), 771, 5170), t[at], pick(.07, .42) * pressure[at])
    layer(y, snap(.067, 105, 584), t[-1] * .78, .45)
    return y


def hiss(t, release=False):
    air = (.46 * noise(t, 205, 1218) + .31 * noise(t, 1123, 3206)
           + .44 * noise(t, 2921, 11223) + .21 * noise(t, 1762, 1982))
    y = air * (1 + .18 * sway(t, 5.) + .10 * sway(t, 34))
    y += .32 * noise(t, 130, 580) * (1 + .37 * sway(t, 1.3))
    if release:
        y *= arch(t, .011, .953, .63) * np.exp(-t * 1.3)
    else:
        y *= (1 + .13 * sway(t, 1.31))
        for _ in range(23):
            layer(y, snap(.017, 934, 6372), pick(0, t[-1]), pick(.18, .52))
    return y


def boiling(t, hot):
    current = .37 * noise(t, 122, 490) + .24 * noise(t, 490, 1688)
    y = current * (.87 + .19 * sway(t, 2.65) + .18 * sway(t, 8.6))
    y += .11 * noise(t, 2412, 6890) * (1 + .31 * sway(t, 2.2))
    if hot:
        # A low kettle beginning to sing. Keep a little turbulence around
        # the narrow jet so the whistle never turns into a steady sine.
        jet = 811 + 30 * sway(t, 1.33) + 6 * sway(t, 11) + 5 * sway(t, 49)
        y += (.31 + .28 * sway(t, 1.27)) * (
            osc(t, jet) + .24 * osc(t, 2.013 * jet) + .79 * noise(t, 732, 915))
        y += .25 * noise(t, 173, 219) + .14 * noise(t, 350, 426)
    else:
        y += .22 * noise(t, 76, 182) * (1 + .32 * sway(t, 1.23))
    for _ in range(round(t[-1] * (89 if hot else 34))):
        at = pick(0, t[-1])
        level = pick(.077, .38 if hot else .72)
        layer(y, bubble(.81 if hot else 1.41), at, level)
        layer(y, snap(.007, 491, 6328), at, level * .52)
    return y


def pump(t):
    rotor = 24.36 + .23 * sway(t, .85) + .071 * sway(t, 5.42)
    bed = sum(g * osc(t, k * rotor, pick(0, TAU))
              for k, g in [(2, .44), (3, .4), (5, .31), (7, .21), (11, .11), (23, .046)])
    y = (.32 * osc(t, 100.) + .124 * osc(t, 200.) + bed
         + .44 * noise(t, 60, 193) + .17 * noise(t, 283, 1086))
    y += .12 * noise(t, 1212, 2413) * (.51 + .49 * osc(t, rotor))
    return y * (1. + .17 * sway(t, 1.78) + .074 * sway(t, 7.69))


def render(name, y, loop=False):
    y = signal.sosfilt(signal.butter(2, 39, btype="high", fs=FS, output="sos"), y)
    if loop:
        # The final part of the same take supplies the attack across the
        # seam. The waveform and its slope stay continuous when wrapping.
        n = round(.62 * FS)
        phase = np.linspace(0, np.pi / 2, n)
        y[:n] = np.cos(phase) * y[-n:] + np.sin(phase) * y[:n]
        y = y[:-n]
    else:
        y[:32] *= np.linspace(0, 1, 32)
        y[-1200:] *= np.linspace(1, 0, 1200)
    y = np.tanh(y / (np.abs(y).max() * .695))
    y *= min(.78 / np.abs(y).max(), (.139 if loop else .146) / rms(y))
    dest = OUT / (name + ".wav")
    sf.write(dest, y, FS, subtype="PCM_16")
    data, rate = sf.read(dest)
    assert rate == FS and np.isfinite(data).all() and data.shape == y.shape
    assert np.abs(data).max() < .792 and rms(data) > .016
    if loop:
        assert abs(data[-1] - data[0]) < np.std(np.diff(data)) * 4
    else:
        assert data[0] == data[-1] == 0
    print(f"{name:12} {len(data)/rate:5.2f}s {20*np.log10(rms(data)):5.1f} dB RMS")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for key, count, make in [
        ("hinge", 3, lambda: friction(False)), ("panel", 3, lambda: hit(True)),
        ("ceramic", 2, lambda: porcelain(True)), ("chime", 1, bell),
        ("spindle", 2, lambda: friction(True)), ("shutter", 2, shutter),
        ("hammer", 3, lambda: hit(False)), ("drop", 4, lambda: drip(False)),
        ("enamel", 3, lambda: drip(True)), ("cloth", 3, rustle),
        ("saucer", 2, lambda: porcelain(False)),
        ("vent", 2, lambda: hiss(seconds(pick(.91, 1.39)), True))
    ]:
        for index in range(count):
            render(key + str(index), make())
    render("steam0", hiss(seconds(7.43)), True)
    render("kettle0", boiling(seconds(8.13), True), True)
    render("water0", boiling(seconds(7.69), False), True)
    render("motor0", pump(seconds(6.96)), True)
