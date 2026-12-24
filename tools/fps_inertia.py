"""Generate the Gallery inertia table from the native FPS rig and wheel prop.

Pass --source the supplied FPS glTF directory or its ZIP, --models the folder
with Revolver.glb, and --out the destination moments.gd. Add --check to verify
an existing table. Sample both grips in their respective weapon frames.
Mesh coordinates below use millimetres, output uses metres and kg.
"""
import argparse
from pathlib import Path

import igl
import numpy as np

from fit_guns import ROOT, rigid_islands
from fps_source import Source, isolate, mounted
from wrist_mass import (CELL, LEFT_MASS, MASSES, RIGHT_MASS, cells, compound,
                        meshes, moment, rigid_parts, vector)


def hands(src, frame):
    """Separate the two UV-split arm meshes in bind space, before posing."""
    # Wheel poses can supply only the wrist and finger chains. Carry the
    # proximal weights along with the wrist here so their old pistol frame
    # never stretches the surface at the cut. Leave complete poses intact.
    frame = frame.copy()
    for arm, wrist in [(12, 28), (19, 56)]:
        end = arm+5
        if np.linalg.norm(frame[wrist, :3, 3]-frame[end, :3, 3]) > .00005:
            idle = mounted(src, src.pose('Idle'))
            transform = frame[wrist]@np.linalg.inv(idle[wrist])
            frame[arm:end+1] = transform @ idle[arm:end+1]
    raw = src.meshes[0]
    v = src.skin(frame, 0)*1000.
    f = raw['tri']
    right = raw['POSITION'][:, 0] < 0.
    if np.any(right[f].any(1) != right[f].all(1)):
        raise ValueError('The arm islands are no longer separate')
    for mask, wrist, elbow in [(right, 56, 20), (~right, 28, 13)]:
        indices, inverse = np.unique(f[mask[f[:, 0]]], return_inverse=True)
        a, b = frame[[wrist, elbow], :3, 3]*1000.
        axis = b-a
        if not len(indices) or np.linalg.norm(axis) < 1.:
            raise ValueError('Missing hand or collapsed forearm')
        yield (v[indices], inverse.reshape(-1, 3)), (a, axis/np.linalg.norm(axis))


def pistol(src, frame):
    parts = {label: (src.skin(frame, k)*1000., src.meshes[k]['tri'])
             for k, label in enumerate(['Frame', 'Slide', 'Magazine'], 1)}
    v, f = parts['Frame']
    # The barrel and both pieces of the trigger are disconnected islands
    # inside PBody. Locate the trigger by its authored pivot, independently
    # of the ordering of triangles or the UV seams.
    islands = rigid_islands(v, f)
    barrel = islands[v[f, 1].max(axis=1).argmax()]
    pivot = frame[86, :3, 3]*1000.
    trigger = np.zeros(len(f), dtype=bool)
    for i in np.unique(islands):
        which = islands == i
        p = v[f[which].ravel()]-pivot
        if np.max(np.abs(p[:, 0])) < 9. and np.max(np.abs(p[:, 2])) < 18. and np.ptp(p[:, 1]) > 15.:
            trigger |= which
    if not trigger.any() or v[f[islands == barrel], 2].min() > -180.:
        raise ValueError('Cannot identify the pistol trigger or barrel')
    parts['Barrel'] = v, f[islands == barrel]
    parts['Trigger'] = v, f[trigger]
    parts['Frame'] = v, f[~trigger & (islands != barrel)]
    return parts


def pistol_mass(parts):
    # Keep the existing gameplay masses. The new prop has no separate
    # hammer mesh, so its share remains in the stationary receiver.
    masses = MASSES['Pistol'].copy()
    masses['Frame'] += masses.pop('Hammer')
    bounds = np.vstack([v for v, f in parts.values()])/CELL
    lo = np.floor(bounds.min(axis=0)).astype(int)
    occupied = np.zeros(np.ceil(bounds.max(axis=0)).astype(int)-lo, dtype=bool)
    result = {}
    for key, mass in masses.items():
        sampled = cells(parts[key])
        where = tuple((sampled-lo).T)
        result[key] = moment(sampled[~occupied[where]], mass)
        occupied[where] = True
    return result


def surface_contact(skin, target, cut=None):
    """Integrate over the surface band within 2 mm on either side of contact."""
    (v, f), (wrist, axis) = skin
    x, t = target
    # Three area-weighted quadrature points per triangle avoid preference
    # for the dense thumb topology. Deeply buried surfaces in the native
    # clasp do not contribute pressure a second time.
    points = v[f]
    samples = (points*.5+points.mean(axis=1)[:, None]*.5).reshape(-1, 3)
    distal = (samples-wrist)@axis <= 0.
    area = np.repeat(igl.doublearea(v, f)/6., 3)[distal]
    samples = samples[distal]
    d2, _, closest = igl.point_mesh_squared_distance(samples, x, t)
    weight = area*np.clip(1.-np.sqrt(np.maximum(d2, 0.))/2., 0., 1.)
    if cut is not None:
        pivot, normal = cut
        weight[(closest-pivot)@normal > 0.] = 0.
        closest = (closest+samples)*.5
    return weight.sum(), weight@closest


def contact(skin, parts, partner=None):
    v, f = parts['Frame']
    if 'Magazine' in parts:
        x, t = parts['Magazine']
        f = np.vstack((f, t+len(v)))
        v = np.vstack((v, x))
    area, first = surface_contact(skin, (v, f))
    if partner is not None:
        for a, b in ((skin, partner), (partner, skin)):
            part, centre = surface_contact(a, *b)
            area += .5*part
            first += .5*centre
    if area <= 0.:
        raise ValueError('No load-bearing palm or finger contact in this pose')
    return first/area*.001


def measure(src, frame, wheel=None):
    right, support = hands(src, frame)
    parts = pistol(src, frame) if wheel is None else meshes(wheel)
    grip = contact(right, parts)
    guard = contact(support, parts, right)
    gun = pistol_mass(parts) if wheel is None else rigid_parts('Revolver', parts)
    one = compound([*gun.values(), moment(cells(*right), RIGHT_MASS)])
    two = compound([one, moment(cells(*support), LEFT_MASS)])
    return dict(loads=(one, two), grip=grip, guard=guard, slide=gun.get('Slide'),
                wrist=right[1][0]*.001, support_wrist=support[1][0]*.001)


def table(guns):
    slide_mass, slide_centre, _ = guns[0]['slide']
    lines = [
        'extends RefCounted',
        '## Generated by tools/fps_inertia.py. Local axes, metres and kg.',
        '## Each load pair is [right hand, both hands]. INERTIA is about CENTRE in kg m².',
        'const PISTOL:=0',
        'const REVOLVER:=1',
        'const MASS:=['+', '.join(vector([m for m, _, _ in g['loads']]) for g in guns)+']',
        'const CENTRE:=[',
    ]
    for gun in guns:
        lines.append('    ['+', '.join(vector(c) for _, c, _ in gun['loads'])+'],')
    lines.extend([']', 'const INERTIA:=['])
    for gun in guns:
        lines.append('    [')
        for _, _, tensor in gun['loads']:
            columns = [vector(c, 9) for c in tensor.T]
            lines.append('        Basis('+',\n              '.join(columns)+'),')
        lines.append('    ],')
    lines.append(']')
    for key in ('grip', 'guard', 'wrist', 'support_wrist'):
        lines.append('const '+key.upper()+':=['+', '.join(vector(g[key]) for g in guns)+']')
    lines.append(f'const SLIDE_MASS:={slide_mass:g}')
    lines.append('const SLIDE_CENTRE:='+vector(slide_centre))
    return '\n'.join(lines)+'\n'


def generate(src, models):
    from fps_contact import grips as pistol_grips
    from fps_wheel import grips as wheel_grips
    isolate(src)
    pistol_hold = pistol_grips(src)['Grip']
    wheel = measure(src, wheel_grips(src)['Wheel'], models/'Revolver.glb')
    return table([measure(src, pistol_hold), wheel])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', required=True, type=Path)
    parser.add_argument('--models', type=Path, default=ROOT/'combat/models')
    parser.add_argument('--out', required=True, type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    text = generate(Source(args.source), args.models)
    if args.check:
        if not args.out.exists() or args.out.read_text() != text:
            raise SystemExit(f'Stale mass properties in {args.out}')
        print('Verified', args.out)
    else:
        args.out.write_text(text)
        print('Generated', args.out)


if __name__ == '__main__':
    main()
