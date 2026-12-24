"""Volume and inertia integration for rigid props and mounted hands."""
import igl
import numpy as np

from fit_guns import GROUPS, Scene, rigid_islands


CELL = .6
# The GLBs encode shape. These masses in kg set the gameplay load for each
# moving part. Occupied cells go to the first overlapping part in this order.
MASSES = {
    'Pistol': dict(Trigger=.009, Hammer=.013, Barrel=.128, Slide=.305, Magazine=.231, Frame=.174),
    'Revolver': dict(Trigger=.011, Hammer=.018, Crane=.035, Cylinder=.295, Extractor=.013,
                     Latch=.005, **{f'Round{i}': .016 for i in range(6)},
                     Grip=.133, Barrel=.360, Frame=.340),
}
RIGHT_MASS, LEFT_MASS = .360, .340


def meshes(path):
    scene = Scene(path)
    parts = {}
    for part in GROUPS[path.stem]:
        key, = scene.by_name(part)
        v = scene.vertices(key)*1000.
        f = scene.accessor(scene.primitives[key][1]['indices']).astype(np.int64).reshape(-1, 3)
        parts[part] = v, f
    return parts


def cells(mesh, cut=None):
    """Generalized winding handles open seams in the imported prop surfaces."""
    v, f = mesh
    limits = f
    if cut is not None:
        wrist, axis = cut
        distal = (v-wrist)@axis <= 0.
        limits = f[distal[f].any(axis=1)]
    bounds = v[np.unique(limits)]/CELL
    lo = np.floor(bounds.min(axis=0)).astype(int)
    hi = np.ceil(bounds.max(axis=0)).astype(int)
    # Bound peak memory for large hand meshes by sampling in slabs.
    occupied = []
    for start in range(lo[0], hi[0], 12):
        grid = np.mgrid[start:min(start+12, hi[0]), lo[1]:hi[1], lo[2]:hi[2]]
        index = grid.reshape(3, -1).T
        # Clip sample centres, retaining the intact mesh for the winding test.
        centres = (index+.5)*CELL
        if cut is not None:
            keep = (centres-wrist)@axis <= 0.
            index, centres = index[keep], centres[keep]
            if not len(index):
                continue
        winding = igl.fast_winding_number(v, f, centres)
        occupied.append(index[abs(winding) > .5])
    return np.vstack(occupied)


def moment(index, mass):
    if not len(index):
        raise ValueError('Empty mass proxy')
    side = CELL*.001
    p = (index+.5)*side
    centre = p.mean(axis=0)
    d = p-centre
    # Uniform cubes, including the second moment within a single cell.
    covariance = d.T@d/len(d)+np.eye(3)*side**2/12.
    return mass, centre, mass*(np.trace(covariance)*np.eye(3)-covariance)


def compound(parts):
    mass = sum(m for m, _, _ in parts)
    centre = sum(m*c for m, c, _ in parts)/mass
    inertia = np.zeros((3, 3))
    for m, c, tensor in parts:
        r = c-centre
        inertia += tensor+m*(np.eye(3)*(r@r)-np.outer(r, r))
    if not np.all(np.linalg.eigvalsh(inertia) > 0.):
        raise ValueError('Invalid compound inertia')
    return mass, centre, inertia


def rigid_parts(label, parts):
    # The barrel and grip are authored as islands of Frame. The revolver
    # barrel shares an open bore with the receiver, so split it at the lug
    # plane (z = -100.530 mm) after the winding test.
    v, f = parts['Frame']
    islands = rigid_islands(v, f)
    axis, name = (2, 'Barrel') if label == 'Pistol' else (1, 'Grip')
    island = islands[np.argmin(v[f][:, :, axis].min(axis=1))]
    parts[name] = v, f[islands == island]
    parts['Frame'] = v, f[islands != island]
    frame = cells(parts['Frame'])
    if label == 'Revolver':
        barrel = (frame[:, 2]+.5)*CELL < -100.530
    bounds = np.vstack([v for v, _ in parts.values()])/CELL
    lo = np.floor(bounds.min(axis=0)).astype(int)
    occupied = np.zeros(np.ceil(bounds.max(axis=0)).astype(int)-lo, dtype=bool)
    result = {}
    for part, mass in MASSES[label].items():
        if label == 'Revolver' and part in ('Frame', 'Barrel'):
            index = frame[barrel if part == 'Barrel' else ~barrel]
        else:
            index = frame if part == 'Frame' else cells(parts[part])
        keys = tuple((index-lo).T)
        result[part] = moment(index[~occupied[keys]], mass)
        occupied[keys] = True
    return result


def vector(v, precision=7):
    values = [f'{x:.{precision}f}'.rstrip('0').rstrip('.') for x in v]
    return f'Vector{len(v)}('+', '.join('0' if s == '-0' else s for s in values)+')'
