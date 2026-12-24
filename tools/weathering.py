"""Build the basement maps from the CC0 scans listed in docs/materials.md."""
from pathlib import Path
import cv2 as cv
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets' / 'basement'
SRC = ROOT / '.work' / 'textures'
N = 2048
RNG = np.random.default_rng(55101)
cv.setNumThreads(3)


def scan(name, map_type='diff', res='2k'):
    return np.asarray(Image.open(SRC / f'{name}_{map_type}_{res}.jpg'), dtype=np.float32) / 255


def save(name, m, folder=OUT):
    a = Image.fromarray((np.clip(m, 0, 1) * 255).astype('uint8'))
    a.save(folder / (name + '.jpg'), quality=95, subsampling=0, optimize=True)


def sat(x):
    return np.clip(x, 0., 1.)


def fbm(frequency, octaves=7, falloff=.73, aspect=1.):
    image = np.zeros((N, N), dtype='float32')
    for i in range(octaves):
        dx, dy = min(N, int(frequency * 2**i)), max(1, min(N, int(frequency * aspect * 2**i)))
        raw = RNG.normal(size=(dy, dx)).astype('float32')
        pad = np.pad(raw, 2, mode='wrap')
        xx, yy = np.meshgrid(np.arange(N, dtype='float32') * dx / N + 2, np.arange(N, dtype='float32') * dy / N + 2)
        image += cv.remap(pad, xx, yy, cv.INTER_CUBIC) * falloff**i
    return (image - image.mean()) / image.std()


def bump(n0, h, strength):
    n = 2 * n0 - 1
    n[..., 0] += strength * (np.roll(h, 1, 1) - np.roll(h, -1, 1))
    n[..., 1] += strength * (np.roll(h, -1, 0) - np.roll(h, 1, 0))
    return n / np.maximum(.001, np.linalg.norm(n, axis=2, keepdims=True)) * .5 + .5


def wall():
    paint = scan('painted_concrete')
    chip = scan('peeling_painted_wall')
    dirt = scan('dirty_concrete')
    base = scan('concrete_wall_005')
    green = paint[..., 1] - paint[..., 0]
    gran = fbm(18, 8, .83)
    flake = fbm(7, 9, .8, .52)
    runs = fbm(34, 7, .8, .085)
    lift = scan('peeling_painted_wall', 'disp')
    wet = sat(.5 + .19 * runs + .17 * fbm(5, 6, .74, .5))
    intact = sat(.55 + (green - .078) * 14 + (lift - .51) * 7
                 + .51 * flake + .28 * gran - .26 * (runs + .1))
    intact = sat((intact - .34)*3.2)
    pigment = sat(.45 * (base[..., 1] - .36) + .56 * chip[..., 0] + .24 * paint[..., 1]
                  + .25 * dirt[..., 1] + .11 - .15 * wet + .02 * gran)
    wear = sat(.75 * dirt + .25 * base) * (.8 + .05 * gran + .07 * flake - .25 * wet)[..., None]
    albedo = (1 - intact[..., None]) * wear + intact[..., None] * pigment[..., None] * np.array([1.13, 1.09, .99], 'f')
    ash = sat(1.0 - 2.4 * (wet - .63))*.36 + .64
    albedo *= ash[..., None]
    save('plaster', albedo)
    n = (.48 * scan('peeling_painted_wall', 'nor_gl') + .52 * scan('concrete_wall_005', 'nor_gl')) * intact[..., None]
    n += (1. - intact[..., None]) * scan('dirty_concrete', 'nor_gl')
    n = bump(n, .44 * cv.GaussianBlur(intact, (5, 5), .7) + .12*gran + .26*lift, 1.25)
    save('plaster_normal', n)
    save('plaster_mask', np.stack((intact, wet, sat(.8+.055*flake+.075*gran-.1*wet)), axis=-1))


def floor():
    dam = scan('damaged_concrete_floor_03')
    grime = scan('dirty_concrete')
    sand = fbm(10, 9, .80)
    chips = fbm(12, 8, .74)
    road = (.50 * dam + .5 * grime) * np.array([.92, .99, 1.05], 'f')
    road *= (1.02 - .13 * sand + .07 * chips)[..., None]
    save('screed', road)
    ns = .53 * scan('dirty_concrete', 'nor_gl') + .47 * scan('damaged_concrete_floor_03', 'nor_gl')
    save('screed_normal', bump(ns, .12 * chips + .18 * sand, 1.25))
    height = .54 * scan('damaged_concrete_floor_03', 'disp') + .46 * scan('dirty_concrete', 'disp')
    ponds = .46 + .15 * fbm(3, 10, .59, 1.5) + .19 * (height - .46) + .012 * sand
    save('screed_mask', np.stack((ponds, height, .5 + .17 * fbm(5, 9, .68)), -1))


def metal():
    steel = scan('rusty_metal_04')
    oxide = scan('rusty_metal_05')
    arm = scan('rusty_metal_04', 'arm')
    spots = fbm(14, 8, .78)
    rust = sat((1. - arm[..., 2] - .61) * 2.65 + spots * .42 - .30)
    color = steel * (.8 + .25*rust[..., None]) * .60 + .40 * oxide * (.56 + .5*rust[..., None])
    save('iron', color)
    n = .54 * scan('rusty_metal_04', 'nor_gl') + .46 * scan('rusty_metal_05', 'nor_gl')
    save('iron_normal', bump(n, .12*rust + .20*spots, .55))
    save('iron_arm', np.stack((arm[..., 0], sat(.34 + .26*rust + spots*.062), sat(.86-.65*rust)), -1))
    leather = scan('fabric_leather_01', 'nor_gl', '1k')
    save('hide_normal', leather, OUT.parent / 'player')


if __name__ == '__main__':
    OUT.mkdir(exist_ok=True, parents=True)
    wall()
    floor()
    metal()
