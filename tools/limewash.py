"""Generate the peeling and seepage atlas for the two long basement walls.

Rows span 24 x 3 metres at 256 px/m. RG is the tangent-space relief,
B is weathering, A identifies the material and how far the lime is undercut.
The alpha channel drives the flake mesh in tools/peeling.gd at bake time.
"""
from pathlib import Path
import math

import cv2 as cv
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "assets" / "basement" / "limewash.png"
PPM = 256
W = PPM * 24
H = PPM * 3
TOP = 2.92
Y = TOP - (np.arange(H, dtype="f")[:, None] + .5) / PPM
cv.setNumThreads(3)


def sat(x):
    return np.clip(x, 0., 1.)


def smooth(a, b, x):
    t = sat((x - a) / (b - a))
    return t * t * (3. - 2. * t)


def blur(x, radius):
    return cv.GaussianBlur(x, (0, 0), radius)


def clouds(rng, size, layers=6, drop=.64, stretch=1.):
    """Metres per lattice point. Independent stretch for gravity-fed stains."""
    noise = np.zeros((H, W), dtype="f")
    for n in range(layers):
        w = min(W, max(2, round(24 / size * 2**n)))
        h = min(H, max(2, round(3 / size * 2**n / stretch)))
        lattice = rng.standard_normal((h, w), dtype=np.float32)
        noise += cv.resize(lattice, (W, H), interpolation=cv.INTER_CUBIC) * drop**n
        if w == W and h == H:
            break
    return (noise - noise.mean()) / noise.std()


def scar(out, x, y, rx, ry, yaw, force):
    """Soft support for an anisotropic impact or a flaking patch."""
    radius = int(max(rx, ry) * PPM * 1.77) + 2
    xi, yi = round(x * PPM), round((TOP - y) * PPM)
    i = slice(max(yi - radius, 0), min(H, yi + radius))
    j = slice(max(xi - radius, 0), min(W, xi + radius))
    if i.stop <= i.start or j.stop <= j.start:
        return
    u = (np.arange(j.start, j.stop, dtype="f")[None, :] - xi) / PPM
    v = (np.arange(i.start, i.stop, dtype="f")[:, None] - yi) / PPM
    c, s = math.cos(yaw), math.sin(yaw)
    distance = ((u*c + v*s) / rx)**2 + ((u*s - v*c) / ry)**2
    np.maximum(out[i, j], force * sat(1. - .31 * distance), out=out[i, j])


def fracture(rng, out, x, y, yaw, length, width, forks=2):
    """Draw discontinuous hairline cracks. Angles start vertically down."""
    while length > .01:
        d = min(length, rng.uniform(.033, .115))
        yaw += rng.normal(0., .34)
        x1 = x + d * math.sin(yaw)
        y1 = y - d * math.cos(yaw)
        samples = np.linspace((x, TOP-y), (x1, TOP-y1), max(3, int(d * 96)))
        samples[1:-1] += rng.normal(0., .0027, (len(samples)-2, 2))
        points = np.round(samples * (16 * PPM)).astype(np.int32)
        cv.polylines(out, [points], False, int(width * 255), 1, cv.LINE_AA, 4)
        if forks and rng.random() < .095:
            angle = yaw + rng.choice([-1., 1.]) * rng.uniform(.73, 1.26)
            fracture(rng, out, x, y, angle, length * rng.uniform(.25, .6), width*.79, forks-1)
        x, y = x1, y1
        length -= d
        width *= .982


def runoff(rng, row):
    streaks = np.zeros((H, W), np.uint8)
    freckles = np.zeros_like(streaks, dtype="f")
    sources = [(rng.uniform(0., 24.), 2.81) for _ in range(72)]
    sources += [(rng.uniform(0., 24.), rng.uniform(.51, 2.41)) for _ in range(22)]
    # Pipe shoes at z=-13.88+2.32k, on the western wall.
    if row == 0:
        sources.extend((9.5+13.88-2.32*k, 1.92) for k in range(10))
    for x, y in sources:
        extent = rng.uniform(.27, 2.36)
        scar(freckles, x, y, rng.uniform(.044, .16), .121, .0, .53)
        for k in range(rng.integers(3, 17)):
            u = x + rng.normal(0., .048)
            start = y + rng.normal(0., .023)
            count = int((extent * rng.random()**1.8 + .053) / .022)
            drift = rng.normal(0., .009)
            ticks = np.arange(count, dtype="f")
            v = TOP - start + ticks * .022
            trail = u + ticks * drift * .022 + np.cumsum(rng.normal(0., .00115, count))
            pixels = np.round(np.stack((trail, v), -1) * (16 * PPM)).astype(np.int32)
            size = max(1, round(1. + 4.1*rng.random()**3))
            power = int(255 * rng.uniform(.21, 1.))
            cv.polylines(streaks, [pixels], False, power, size, cv.LINE_AA, 4)
            if rng.random() < .57:
                cv.circle(streaks, pixels[-1], int(9.5 * size), power, -1, cv.LINE_AA, 4)
    flow = streaks.astype("f") / 255.
    return .69 * flow + .37 * blur(flow, 1.18) + .21 * blur(flow, 4.) + freckles


def rivulets(row):
    """Thin runs left by separate drops following the same porous paths."""
    rng = np.random.default_rng(746+row)
    stains = np.zeros((H, W), dtype="uint8")
    vents = [(rng.uniform(.08, 23.92), rng.uniform(1.3, 2.71)) for _ in range(63)]
    if row:
        vents += [(7.67,1.81),(8.03,1.74),(8.23,1.93),(8.46,1.61),(14.63,1.72),
                  (9.624,1.38),(10.204,1.803),(10.568,1.748)]
    else:
        vents += [(9.5+13.88-2.32*k, 1.94) for k in range(10)]
        vents += [(16.26,1.83),(16.72,1.96),(16.99,1.74),(2.77,1.89)]
    for x, y in vents:
        for i in range(rng.integers(3, 10)):
            u = x + rng.normal(0., .051)
            h = y + rng.normal(0., .062)
            strength = rng.uniform(.26, .97)
            drift = rng.normal(0., .013)
            length = rng.uniform(.09, 1.47) * (1.-.33*(i%3))
            trace = np.arange(0., length, .019)
            path = np.cumsum(rng.normal(0., .00125, len(trace))) + u + trace * drift
            pixels = np.round(np.stack((path, TOP-h+trace), -1) * (16 * PPM)).astype(np.int32)
            thickness = rng.integers(1, 4)
            for k, (p, q) in enumerate(zip(pixels, pixels[1:])):
                drag = (1.-.52*k/len(pixels)) * rng.uniform(.55, 1.31)
                shade = min(255, int(255*strength*drag))
                cv.line(stains, p, q, shade, int(max(1, round(drag*thickness))), cv.LINE_AA, 4)
                if rng.random()<.14:
                    cv.circle(stains, p, int(22*drag), shade, -1, cv.LINE_AA, 4)
                if rng.random()<.063:
                    cv.ellipse(stains, p, (12, 38), 0., 0., 360., shade, -1, cv.LINE_AA, 4)
    flow = stains.astype("f")/255.
    return .94*flow + .32*blur(flow, 1.4) + .28*blur(flow, 5.2)


def scoring(row):
    """Intermittent traces of formwork just visible through the top coat."""
    rng = np.random.default_rng(5139+row)
    marks = np.zeros((H,W), dtype="uint8")
    for y in (1.91,2.38):
        h = PPM*(TOP-y)
        u = 0.
        while u < W:
            width = rng.uniform(.07,1.34)*PPM
            ticks = np.arange(0., width, 5.)
            offset = np.cumsum(rng.normal(0., .16, len(ticks))) + rng.uniform(-.82, .82)
            xy = np.round(np.stack((u+ticks,h+offset), -1)*16).astype(np.int32)
            color = int(255*rng.uniform(.17,.61))
            cv.polylines(marks, [xy], False, color, 1, cv.LINE_AA, 4)
            u += width + rng.uniform(.11,.87) * PPM
    return marks.astype("f")/255.


def plates(row, cracks):
    """Large, angular shear failures cluster around the overhead grip line."""
    torn = np.zeros((H, W), dtype="uint8")
    shards = [
        [
            [(9.92,1.49),(10.02,1.62),(10.09,1.59),(10.05,1.68),(10.17,1.79),
             (10.4,1.83),(10.47,1.95),(10.51,1.91),(10.47,1.77),(10.31,1.7),
             (10.27,1.55),(10.15,1.51),(10.18,1.56)],
            [(10.42,1.66),(10.39,1.57),(10.33,1.58),(10.36,1.68)],
            [(11.76,1.74),(11.82,1.38),(11.88,1.31),(11.91,1.56),(11.85,1.69)],
            [(16.23,1.67),(16.31,1.72),(16.39,1.83),(16.45,1.84),(16.5,1.94),
             (16.71,2.1),(16.66,1.98),(16.53,1.94),(16.54,1.83),(16.65,1.88),
             (16.52,1.73),(16.42,1.79),(16.39,1.69)],
            [(16.65,1.92),(16.84,2.12),(16.81,2.28),(16.76,2.19),(16.67,2.15)],
            [(5.04,1.53),(5.16,1.89),(5.32,1.92),(5.37,2.17),(5.48,1.98),
             (5.46,1.84),(5.22,1.73),(5.21,1.62)],
            [(12.45,.335),(12.611,.505),(12.703,.568),(12.847,.597),
             (12.894,.796),(13.016,.724),(13.177,.812),(13.153,.693),
             (13.103,.685),(13.148,.522),(12.952,.391),(12.877,.473),
             (12.647,.349),(12.596,.435)],
            [(12.802,.337),(12.925,.305),(12.971,.158),(12.918,.128)],
            [(13.211,.488),(13.296,.492),(13.382,.704),(13.295,.692)],
        ],
        [
            [(7.89,1.44),(7.94,1.58),(8.05,1.62),(8.11,1.79),(8.18,1.81),
             (8.19,1.86),(8.31,1.97),(8.29,1.84),(8.21,1.72),(8.19,1.61),
             (8.12,1.62),(8.11,1.55),(8.,1.53),(7.98,1.56)],
            [(8.265,1.68),(8.29,1.78),(8.42,1.86),(8.48,1.99),(8.59,2.04),
             (8.48,1.84),(8.435,1.85),(8.38,1.72)],
            [(8.28,1.92),(8.38,2.01),(8.39,2.11),(8.48,2.18),(8.47,2.28),
             (8.6,2.38),(8.57,2.19),(8.51,2.16),(8.52,2.08),(8.42,2.05),
             (8.39,1.9),(8.3,1.81)],
            [(8.34,1.54),(8.44,1.65),(8.47,1.51),(8.41,1.43),(8.37,1.49)],
            [(8.29,1.45),(8.34,1.38),(8.32,1.31),(8.27,1.41)],
            [(14.29,1.48),(14.43,1.68),(14.57,1.71),(14.62,1.83),(14.7,1.86),
             (14.69,1.97),(14.87,2.12),(14.77,1.78),(14.68,1.81),
             (14.61,1.63),(14.53,1.65),(14.49,1.56)],
            [(14.87,1.59),(14.92,1.54),(14.94,1.69),(14.88,1.72)],
            [(18.63,1.56),(18.66,1.84),(18.82,1.92),(18.75,1.72)],
            [(8.912,1.899),(9.026,2.046),(9.104,2.265),(9.138,2.203),
             (9.187,2.319),(9.211,2.255),(9.179,2.153),(9.17,2.01),(9.008,1.982)],
            [(9.086,1.801),(9.262,1.838),(9.431,2.134),(9.407,1.975),
             (9.332,1.855),(9.24,1.812),(9.101,1.747)],
            [(9.498,1.245),(9.633,1.344),(9.636,1.386),(9.761,1.497),
             (9.929,1.518),(10.017,1.595),(10.042,1.548),(9.933,1.43),
             (9.875,1.363),(9.802,1.411),(9.768,1.314),(9.621,1.311)],
            [(9.924,1.64),(10.048,1.713),(10.106,1.816),(10.131,1.755),
             (10.298,1.804),(10.239,1.691),(10.136,1.641),(10.102,1.551),
             (10.077,1.633),(9.966,1.593)],
            [(10.173,1.465),(10.222,1.593),(10.395,1.628),(10.492,1.789),
             (10.54,1.758),(10.484,1.651),(10.39,1.529),(10.259,1.493)],
            [(10.392,1.893),(10.52,1.921),(10.613,2.094),(10.713,2.151),
             (10.655,2.002),(10.609,1.969),(10.595,1.901),(10.492,1.839)],
            [(10.045,1.38),(10.118,1.475),(10.148,1.391),(10.085,1.244)],
        ],
    ][row]
    rng = np.random.default_rng(311+row)
    for outline in shards:
        if row and outline[0][0]<8.9:
            outline = [(x-.348,y-.034) for x,y in outline]
        coords = np.array([(x*PPM, (TOP-y)*PPM) for x, y in outline], dtype="f")
        cv.fillPoly(torn, [np.rint(coords).astype("i")], 255)
        x, y = outline[0]
        fracture(rng, cracks, x, y, rng.uniform(-1.65, .25), rng.uniform(.09, .43), .72, 1)
        x, y = max(outline, key=lambda p:p[1])
        fracture(rng, cracks, x, y, rng.uniform(1.81, 3.24), rng.uniform(.15, .55), .81, 2)
    # Break the sharp corners along the brittle edge - keep the large
    # silhouette but tear the thinner bridges and expose isolated chips.
    yy, xx = np.indices(torn.shape, dtype="f")
    xx += 1.71 * clouds(rng,.061,4,.63)
    yy += 1.78 * clouds(rng,.042,4,.72)
    wet = cv.remap(torn, xx, yy, cv.INTER_LINEAR).astype("f") / 255.
    near = blur(wet,5.)
    soft = blur(wet,.87)
    return .586*soft + .52*near + .272*blur(soft,12.) + .063*clouds(rng,.013,3,.67)


def spalling(rng, row, damp, cracks, torn):
    spots = np.zeros((H, W), dtype="f")
    # x, y, radii, angle. Broad failures near the gripping height and wet feet.
    groups = [
        [(2.29, .72, .35, .141, -.71), (3.51, 2.18, .19, .23, .6),
         (7.82, 1.48, .21, .29, -.071), (11.18, .94, .141, .176, .65),
         (10.72, 1.78, .115, .181, -.24), (15.83, .67, .368, .16, -.358),
         (17.46, 1.39, .183, .29, -.44), (22.52, .45, .26, .18, -.35)],
        [(1.31, .75, .21, .27, .244), (4.39, 2.39, .58, .14, .21),
         (7.32, 1.82, .064, .14, .58), (8.57, .426, .29, .18, -.4),
         (12.52, .775, .16, .315, .61), (14.33, 1.291, .237, .12, -.71),
         (15.74, .656, .162, .236, -.284), (18.35, 1.83, .164, .358, .31),
         (21.84, .39, .34, .17, -.51)],
    ][row]
    for _ in range(82):
        width = rng.uniform(.029, .171)
        groups.append((rng.random()*24., rng.uniform(.08, 2.79), width,
                       width * rng.uniform(.36, 1.82), rng.uniform(-1.35, 1.35)))
    for x, y, rx, ry, yaw in groups:
        scar(spots, x, y, rx, ry, yaw, rng.uniform(.97, 1.29))
        for _ in range(9):
            dx, dy = rng.normal(0., (.95*rx, .91*ry))
            c, s = math.cos(yaw), math.sin(yaw)
            r = rng.uniform(.15, .55)
            scar(spots, x + dx*c - dy*s, y - dx*s - dy*c, r*rx, r*ry,
                 yaw + rng.normal(0., .42), rng.uniform(.61, 1.21))
    # Salt lifts small chips in clumps, especially just above the highest
    # historical waterline. Leave broad islands of undisturbed paint.
    coarse = clouds(rng, .265, 6, .674)
    middle = clouds(rng, .058, 5, .673, 1.34)
    grit = clouds(rng, .012, 3, .636)
    wet = 1. - smooth(.055, .57, Y + .073 * coarse)
    crust = sat(.4 + .31 * coarse + .051 * damp)
    edge = np.maximum(.25 * wet + spots, .51 * wet + .28 * crust)
    edge += .28 * blur(cracks, .66) + .058 * damp
    edge += .11 * coarse + .14 * middle + .093 * grit
    np.maximum(edge, torn + .116 * middle + .118 * grit, out=edge)
    if row:
        # Keep intact islands either side of the main shear scar.
        u = (np.arange(W, dtype="f")[None, :] + .5)/PPM
        limit = smooth(6.96,7.44,u)*smooth(8.84,8.29,u)*smooth(1.28,1.58,Y)
        edge -= .263*limit*(1.-smooth(.16,.47,torn))
    # A scattered fringe of fingernail-sized chips around the broader losses.
    points = np.zeros_like(spots)
    for _ in range(460):
        x, y = rng.uniform(.04, 23.96), rng.uniform(.12, 2.74)
        scale = rng.uniform(.003, .023)
        for k in range(rng.integers(2, 11)):
            a, b = rng.normal(0., (.059, .082))
            radius = scale * rng.uniform(.31, 1.35)
            scar(points, x+a, y+b, radius, radius*rng.uniform(.49, 2.53),
                 rng.uniform(-.88, .88), rng.uniform(.58, 1.18))
    np.maximum(edge, points + .18*middle + .112*grit + wet*.143, out=edge)
    coat = smooth(.783, .914, edge)
    core = smooth(.926, 1.068, edge + .12*clouds(rng, .085, 5, .62))
    # Exposed concrete is inset from the edge of the skim coat.
    core *= smooth(.36, .86, blur(coat, 1.14)) * coat
    return coat, core, wet


def panel(row):
    rng = np.random.default_rng(21791 + row * 839)
    cracks = np.zeros((H, W), np.uint8)
    for _ in range(58):
        fracture(rng, cracks, rng.uniform(.18, 23.82), rng.uniform(.72, 2.98),
                 rng.uniform(-1.17, 1.17), rng.uniform(.22, 1.52), rng.uniform(.39, .98))
    torn = plates(row, cracks)
    cracks = cracks.astype("f") / 255. + scoring(row)
    leaks = .875*runoff(rng, row) + .96*rivulets(row)
    rain = clouds(rng, .17, 7, .704, 6.7)
    tide = clouds(rng, .33, 6, .676, 1.52)
    pores = clouds(rng, .037, 4, .746)
    ceiling = 1.-smooth(.063, 1.39, 2.77-Y + .181*tide)
    damp = sat(.171 + .112*rain + .081*tide + .238*ceiling + .47*leaks)
    coat, core, wet = spalling(rng, row, damp, cracks, torn)
    # Heights in millimetres. A slightly raised rolled paint edge and a
    # 7–11 mm fall to the coarse aggregate beneath a thin lime veneer.
    end = sat(blur(coat, 1.87) * 2.2)
    cut = sat(blur(core, 1.32) * 2.2)
    lip = (1.-coat) * end + .35 * (1.-core) * cut
    hollow = coat * (1.-blur(coat, 1.13)) + core * (1.-blur(core, 1.53))
    height = (2.76 + .73*tide) * lip - 3.36*coat - 7.72*core
    height += .87*pores*core - 3.09*cracks + .69*leaks
    height = blur(height, .638)
    scale = .5 * PPM / 1000.
    nx = (np.roll(height, 1, 1) - np.roll(height, -1, 1))*scale
    ny = (np.roll(height, -1, 0) - np.roll(height, 1, 0))*scale
    inv = .5 / np.sqrt(1.+nx**2+ny**2)
    # Material and shadow are independent of the pigment. Chipped portions
    # reveal either the warm chalk ground or the deeper aggregate.
    layer = .074 + .433*coat + .326*core + .135*sat(2.4*hollow)
    weather = .608 - .389*damp - .115*wet + .063*tide + .042*pores
    weather -= .148*sat(leaks*1.56) + .433*cracks + .17*hollow
    weather += .046*lip + .012*rain
    print(f"row {row}: paint loss {100*coat.mean():.1f}%, concrete {100*core.mean():.1f}%")
    return np.stack((.5+nx*inv, .5+ny*inv, sat(weather), sat(layer)), -1)


if __name__ == "__main__":
    atlas = np.concatenate([np.rint(panel(row)*255).astype("uint8") for row in (0, 1)])
    Image.fromarray(atlas).save(OUT, compress_level=7)
