"""Measure contacts on the supplied Cransh rig and the gallery props.

Run with Python, NumPy, SciPy and libigl from tools/requirements.txt.
    python tests/fps_contacts.py /path/to/fps_pistol_animations.zip

The input can also be the extracted glTF directory. The report uses mm.
The triangle-pair counts come from CGAL. Depth is sampled only at vertices
classified as inside by the generalized winding number. These are complementary
measurements because a pair of edges can cross without any vertex inside.
The pistol allows up to 3 mm of glove compression against its fixed grip.
Use --strict to require a completely clear grip. The slide is tested over
the full 31 mm of travel. Trigger poses are sampled in both local and
mounted coordinates, with triangle-to-triangle clearance at each sample.

Arm weights follow the wrist rigidly for this offline check. The runtime
elbow solver and animated cylinder positions are outside the static poses.
"""
import argparse
from dataclasses import dataclass
from importlib.util import module_from_spec, spec_from_file_location
import json
from pathlib import Path
import sys

import igl
from igl.copyleft.cgal import intersect_other, remesh_self_intersections
import numpy as np
from scipy.spatial.transform import Rotation, Slerp

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from fit_guns import Scene, rigid_islands
from fps_source import Source, isolate, mounted
import fps_contact
import fps_utility
import fps_wheel


@dataclass
class Surface:
    vertices: np.ndarray
    faces: np.ndarray
    bones: np.ndarray | None = None

    def subset(self, face_mask):
        ids, inverse = np.unique(self.faces[face_mask], return_inverse=True)
        return Surface(self.vertices[ids], inverse.reshape(-1, 3),
                       self.bones[ids] if self.bones is not None else None)

    def rotated(self, pivot, radians):
        rot = Rotation.from_rotvec([radians, 0., 0.]).as_matrix()
        return Surface((self.vertices - pivot) @ rot.T + pivot, self.faces)


def prop(path, names, mirrored=False):
    model = Scene(path)
    parts = []
    for name in names:
        keys = model.by_name(name)
        if not keys:
            raise ValueError(f'{path} lacks {name}')
        parts.extend(model.triangles(k) for k in keys)
    triangles = np.concatenate(parts).reshape(-1, 3)*1000.
    vertices, inverse = np.unique(triangles, axis=0, return_inverse=True)
    faces = inverse.reshape(-1, 3)
    if mirrored:
        vertices[:, 0] *= -1.
        faces = faces[:, ::-1].copy()
    return Surface(vertices, faces)


def joined(*objects):
    vertices, faces, offset = [], [], 0
    for part in objects:
        vertices.append(part.vertices)
        faces.append(part.faces + offset)
        offset += len(part.vertices)
    return Surface(np.vstack(vertices), np.vstack(faces))


def crossings(body, other=None):
    if other is None:
        return len(remesh_self_intersections(
            body.vertices, body.faces, detect_only=True
        )[2])
    return len(intersect_other(
        body.vertices, body.faces, other.vertices, other.faces, detect_only=True
    )[0])


def distances(points, target):
    return np.sqrt(igl.point_mesh_squared_distance(
        points, target.vertices, target.faces
    )[0])


def clearance(body, other):
    # A vertex sample bounds the search. Check all triangles whose bounding
    # boxes could improve on that distance, including edge-to-edge minima.
    best = float(distances(body.vertices, other).min())
    a, b = body.vertices[body.faces], other.vertices[other.faces]
    lo, hi = b.min(1), b.max(1)
    start, end = a.min(1), a.max(1)
    nearby = ((start-best <= hi.max(0)) & (end+best >= lo.min(0))).all(1)
    for i in np.flatnonzero(nearby):
        hits = ((start[i]-best <= hi) & (end[i]+best >= lo)).all(1)
        for j in np.flatnonzero(hits):
            d, _, _ = igl.simplex_simplex_squared_distance(a[i], b[j])
            best = min(best, float(np.sqrt(d)))
    return best


def slide_volume(slide, travel):
    # Translating each triangle along +Z sweeps a prism. Include both end
    # caps and the strip swept by every edge, skipping zero-area strips.
    f = slide.faces
    edges = np.vstack([f[:, (0, 1)], f[:, (1, 2)], f[:, (2, 0)]])
    i, j = np.unique(np.sort(edges, axis=1), axis=0).T
    v = slide.vertices
    mask = np.any(v[i, :2] != v[j, :2], axis=1)
    i, j = i[mask], j[mask]
    n = len(v)
    faces = np.vstack([f, f+n, np.column_stack((i, j, i+n)),
                       np.column_stack((j, j+n, i+n))])
    return Surface(np.vstack([v, v+[0., 0., travel]]), faces)


def depth(body, other):
    winding = igl.winding_number(other.vertices, other.faces, body.vertices)
    inside = body.vertices[winding > .5]
    if not len(inside):
        return 0.
    return round(float(distances(inside, other).max()), 4)


def pistol(src, idle):
    def part(i):
        return Surface(src.skin(idle, i)*1000., src.meshes[i]['tri'])
    frame, slide, magazine = (part(i) for i in (1, 2, 3))
    ids = rigid_islands(frame.vertices, frame.faces)
    moving = np.zeros(len(ids), bool)
    pivot = idle[86, :3, 3]*1000.
    # Both islands of the authored trigger are rigidly weighted to PBody.
    for index in np.unique(ids):
        mask = ids == index
        v = frame.vertices[frame.faces[mask].ravel()]
        if (np.max(abs(v[:, 0])) < 9. and np.max(v[:, 1]) < pivot[1]
                and np.min(v[:, 1]) < pivot[1]-15.):
            moving |= mask
    if len(np.unique(ids[moving])) != 2:
        raise ValueError('Expected the two trigger components of the Cransh pistol')
    return frame.subset(~moving), frame.subset(moving), slide, magazine


class Arms:
    def __init__(self, src, idle):
        self.src, self.idle = src, idle
        mesh = src.meshes[0]
        # Weld UV seams by their rest positions, never by posed coordinates.
        _, self.ids, inv = np.unique(mesh['POSITION'], axis=0, return_index=True,
                                     return_inverse=True)
        self.faces = inv.ravel()[mesh['tri']]
        best = mesh['WEIGHTS_0'][self.ids].argmax(axis=1)
        self.bones = mesh['joint'][self.ids, best]
        self.left = mesh['POSITION'][self.ids, 0] > 0.
        if not np.all(np.ptp(self.left[self.faces].astype(int), axis=1) == 0):
            raise ValueError('The arm islands are no longer separate')

    def pose(self, frame):
        carried = frame.copy()
        for arm, wrist in [(11, 28), (18, 56)]:
            delta = frame[wrist] @ np.linalg.inv(self.idle[wrist])
            carried[arm:arm+7] = delta @ self.idle[arm:arm+7]
        vertices = self.src.skin(carried, 0)[self.ids]*1000.
        body = Surface(vertices, self.faces, self.bones)
        left = self.left[self.faces[:, 0]]
        return body.subset(left), body.subset(~left)

    def verify_pose(self, name, frame, wrists):
        active = np.concatenate([np.arange(i, i+25) for i in wrists])
        others = np.setdiff1d(np.arange(len(frame)), active)
        if not np.array_equal(frame[others], self.idle[others]):
            raise AssertionError(f'{name} changed a node outside its hand subtree')
        rot = frame[active, :3, :3]
        if (not np.isfinite(frame).all() or
                np.max(abs(np.linalg.det(rot)-1.)) > 1.e-10 or
                np.max(abs(rot @ rot.transpose(0, 2, 1)-np.eye(3))) > 1.e-10):
            raise AssertionError(f'{name} scales or shears a hand joint')
        fingers = np.setdiff1d(active, wrists)
        parents = self.src.parent[fingers]
        base = np.linalg.solve(self.idle[parents], self.idle[fingers])
        local = np.linalg.solve(frame[parents], frame[fingers])
        err = float(np.linalg.norm(base[:, :3, 3]-local[:, :3, 3], axis=1).max())
        if err > 1.e-11:
            raise AssertionError(f'{name} moved a finger joint relative to its parent')
        change = np.linalg.solve(base, local)[:, :3, :3]
        for joint, matrix in zip(fingers, change):
            offset = int(joint - (56 if joint >= 56 else 28))
            if offset in (2, 7, 12, 17, 21):
                # Rx(spread) @ Rz(flex) has an exactly zero X,Z component.
                angular_error = abs(matrix[0, 2])
            elif offset in (3, 4, 8, 9, 13, 14, 18, 19, 22, 23):
                angular_error = np.max(abs(matrix[:, 2]-[0., 0., 1.]))
            else:
                angular_error = np.max(abs(matrix-np.eye(3)))
            if angular_error > 1.e-10:
                raise AssertionError(f'{name} rolls or moves an inactive joint {joint}')
        return err


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def interpolate(src, start, end, t, local):
    # The only moving chain between Grip and Pull is the right index.
    chain = np.arange(58, 62)
    a, b = start.copy(), end.copy()
    if local:
        for pose in (a, b):
            pose[chain] = np.linalg.solve(pose[src.parent[chain]], pose[chain])
    for i in chain:
        keys = Rotation.from_matrix([a[i, :3, :3], b[i, :3, :3]])
        a[i, :3, :3] = Slerp([0., 1.], keys)(t).as_matrix()
        a[i, :3, 3] += t*(b[i, :3, 3]-a[i, :3, 3])
        if local:
            a[i] = a[src.parent[i]] @ a[i]
    return a


def trigger_sweep(arms, rest, pulled, trigger, pivot, angle, samples, housing, front=None):
    fixed = np.setdiff1d(np.arange(len(rest)), np.arange(58, 62))
    require(np.allclose(rest[fixed], pulled[fixed], atol=1.e-10, rtol=0.),
            'Pull changed a node outside the right index')
    result = {}
    for local in (True, False):
        trace = []
        for t in np.linspace(0., 1., samples):
            frame = interpolate(arms.src, rest, pulled, t, local)
            left, right = arms.pose(frame)
            index = right.subset(np.isin(right.bones[right.faces], [58, 59, 60]).all(1))
            pad = right.subset(np.isin(right.bones[right.faces], [59, 60]).any(1))
            moving = trigger.rotated(pivot, angle*t)
            for label, count in (
                ('self', crossings(right)),
                ('other hand', crossings(right, left)),
                ('trigger', crossings(right, moving)),
                ('front guard', crossings(index, front or housing)),
                ('middle or distal phalanx against frame', crossings(pad, housing)),
            ):
                require(count == 0, f'At {t:.4f}, {count} triangle pairs intersect {label}')
            gap = clearance(moving, index)
            require(gap < 1., f'Index loses the trigger at {t:.4f}, {gap:.4f} mm')
            trace.append(gap)
        result['local' if local else 'world'] = {
            'samples': samples,
            'intersecting_pairs': 0,
            'sampled_gap_range_mm': np.round([min(trace), max(trace)], 4).tolist(),
        }
    return result


def two_hands(arms, frame):
    left, right = arms.pose(frame)
    return {
        'left_self': crossings(left),
        'right_self': crossings(right),
        'between_hands': crossings(left, right),
        'left_in_right_mm': depth(left, right),
        'right_in_left_mm': depth(right, left),
    }


def pistol_report(arms, poses, samples, strict):
    body, trigger, slide, magazine = pistol(arms.src, arms.idle)
    front = body.subset(body.vertices[body.faces, 2].mean(1) < -95.)
    pivot = np.array([-.4, -34., -102.1])
    travel = 31.
    swept = slide_volume(slide, travel)
    report = {}
    for name, frame, angle in [('Idle', arms.idle, 0.), ('Grip', poses['Grip'], 0.),
                                ('PistolPull', poses['PistolPull'], -.18)]:
        left, right = arms.pose(frame)
        stats = two_hands(arms, frame)
        if name != 'Idle':
            require(not any(stats.values()), f'{name} has a hand collision {stats}')
            hands = joined(left, right)
            require(not crossings(hands, swept), f'{name} touches the moving slide')
            stats['slide_sweep'] = {
                'travel_mm': travel, 'intersecting_pairs': 0,
                'minimum_gap_mm': round(clearance(hands, swept), 4),
            }
        for label, target in [('body', body), ('magazine', magazine),
                              ('trigger', trigger.rotated(pivot, angle)), ('slide', slide)]:
            reach = {
                'left_pairs': crossings(left, target),
                'right_pairs': crossings(right, target),
                'right_in_prop_mm': depth(right, target),
            }
            stats[label] = reach
            if name == 'Idle':
                continue
            require(not reach['left_pairs'], f'{name} support enters {label}')
            if strict or label in ('trigger', 'slide'):
                require(not reach['right_pairs'], f'{name} shooting hand enters {label}')
            else:
                # The glove can compress a little against the fixed grip.
                require(reach['right_in_prop_mm'] <= 3.,
                        f'{name} exceeds 3 mm of glove contact with {label}')
        report[name] = stats
    report['sweep'] = trigger_sweep(arms, poses['Grip'], poses['PistolPull'],
                                    trigger, pivot, -.18, samples, body, front)
    return report


def utility_report(arms, poses, folder, flashlight):
    lamp = prop(flashlight, ['Barrel'], mirrored=True)
    knife = prop(folder/'Knife.glb', ['Blade', 'Handle'])
    result = {}
    for name, target, side, wrist in [('LanternHand', lamp, 0, 28), ('Knife', knife, 1, 56)]:
        hand = arms.pose(poses[name])[side]
        # Only the hand is mounted. A rigid extension of the stock forearm
        # through a moved wrist is not the final runtime forearm.
        hand = hand.subset((hand.bones[hand.faces] >= wrist).all(1))
        require(not crossings(hand), f'{name} has a self-intersection')
        require(not crossings(hand, target), f'{name} intersects the prop')
        gaps = []
        for offset in (4, 9, 14, 19, 23):
            pad = hand.vertices[hand.bones == wrist+offset]
            gaps.append(float(distances(pad, target).min()))
        require(max(gaps) < 1., f'{name} has a detached pad {gaps}')
        result[name] = {
            'intersecting_pairs': 0, 'pad_vertex_gap_mm': np.round(gaps, 4).tolist()
        }
    return result


def wheel_report(arms, poses, folder, samples):
    path = folder / 'Revolver.glb'
    body = prop(path, ['Frame', 'Hammer', 'Crane', 'Cylinder', 'Extractor', 'Latch',
                       *[f'Round{i}' for i in range(6)]])
    trigger = prop(path, ['Trigger'])
    pivot = np.array([0., -21.755, -44.536])
    report = {}
    for name, angle in [('Wheel', 0.), ('WheelPull', -.12)]:
        stats = two_hands(arms, poses[name])
        for side, hand in zip(('left', 'right'), arms.pose(poses[name])):
            stats[side+'_body_pairs'] = crossings(hand, body)
            stats[side+'_trigger_pairs'] = crossings(hand, trigger.rotated(pivot, angle))
        require(not any(stats.values()), f'{name} has a collision {stats}')
        report[name] = stats
    report['sweep'] = trigger_sweep(arms, poses['Wheel'], poses['WheelPull'],
                                    trigger, pivot, -.12, samples, body)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, help='Cransh glTF archive or directory')
    parser.add_argument('--models', type=Path, default=ROOT/'combat/models')
    parser.add_argument('--flashlight', type=Path, default=ROOT/'assets/player/Flashlight.glb')
    parser.add_argument('--contact', type=Path, help='Test another local fps_contact.py')
    parser.add_argument('--only', choices=['pistol', 'utility', 'wheel'])
    parser.add_argument('--samples', type=int, default=33,
                        help='Samples for each of the local and world trigger sweeps')
    parser.add_argument('--strict', action='store_true',
                        help='Reject even inherited right hand contact inside the pistol grip')
    args = parser.parse_args()
    if args.samples < 2:
        parser.error('--samples must include both endpoints')
    src = Source(args.source)
    isolate(src)
    arms = Arms(src, mounted(src, src.pose('Idle')))
    contact = fps_contact
    if args.contact:
        spec = spec_from_file_location('candidate_grip', args.contact)
        contact = module_from_spec(spec)
        spec.loader.exec_module(contact)
    report = {}
    for label, module in [('pistol', contact), ('utility', fps_utility), ('wheel', fps_wheel)]:
        if args.only and args.only != label:
            continue
        poses = module.grips(src)
        errors = []
        for name, pose in poses.items():
            wrists = {'LanternHand': [28], 'Knife': [56]}.get(name, [28, 56])
            errors.append(arms.verify_pose(name, pose, wrists))
        if label == 'pistol':
            result = pistol_report(arms, poses, args.samples, args.strict)
        elif label == 'utility':
            result = utility_report(arms, poses, args.models, args.flashlight)
        else:
            result = wheel_report(arms, poses, args.models, args.samples)
        result['poses_checked_for_rigidity'] = list(poses)
        result['max_joint_translation_error_m'] = max(errors)
        report[label] = result
    print(json.dumps(report, indent=2, allow_nan=False))


if __name__ == '__main__':
    main()
