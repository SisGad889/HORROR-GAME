"""Re-skin the shipped GLB at measured simulation ticks and check clearances.

Run tests/dump_poses.gd before this audit. Godot names and glTF joint indices
can have different orders. The transforms in the dump already include the
inverse bind matrix. No Blender files or build cache required.
"""
import argparse
import json
from pathlib import Path
import struct
import numpy as np
from scipy.sparse import csr_matrix

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / '.work'
GLB = ROOT / 'assets/creature/Crawler.glb'
# Keep these dimensions in sync with tools/build_basement.gd.
LAMPS = [(-.68, 2.435, -11.65), (-.84, 2.37, -6.79), (-.711, 2.49, 2.39),
         (.51, 2.52, 8.65), (5.43, 2.48, 8.242), (11.13, 2.525, 7.953),
         (16.24, 2.43, 8.71)]
SURFACES = ('floor', 'wall', 'pipe', 'ceiling', 'overhead', 'lamp')


def read_glb():
    with GLB.open('rb') as src:
        magic, version, _, size, kind = struct.unpack('<4sIII4s', src.read(20))
        assert (magic, version, kind) == (b'glTF', 2, b'JSON')
        doc = json.loads(src.read(size))
        size, kind = struct.unpack('<I4s', src.read(8))
        assert kind == b'BIN\0'
        payload = src.read(size)
    primitive = doc['meshes'][0]['primitives'][0]

    def channel(key):
        acc = doc['accessors'][primitive['attributes'][key]]
        view = doc['bufferViews'][acc['bufferView']]
        n = {'VEC3': 3, 'VEC4': 4}[acc['type']]
        dtype = np.dtype({5126: '<f4', 5123: '<u2'}[acc['componentType']])
        offset = view.get('byteOffset', 0) + acc.get('byteOffset', 0)
        return np.ndarray((acc['count'], n), dtype, payload, offset,
                          (view.get('byteStride', n*dtype.itemsize), dtype.itemsize))

    names = [doc['nodes'][i]['name'] for i in doc['skins'][0]['joints']]
    mesh = channel('POSITION')
    ids, weights = channel('JOINTS_0'), channel('WEIGHTS_0')
    assert ids.max() < len(names) and np.all(weights >= 0)
    assert np.abs(weights.sum(1)-1.).max() < .00001
    # Merge UV seams only when their skin bindings match, too.
    v, keep, inv = np.unique(mesh, axis=0, return_index=True, return_inverse=True)
    inv = inv.ravel()
    if not (np.array_equal(ids, ids[keep][inv]) and np.array_equal(weights, weights[keep][inv])):
        return names, mesh, ids, weights
    return names, v, ids[keep], weights[keep]


def distances(p):
    x, y, z = p.T
    width = np.interp(x, [4.65, 7.5, 10.98, 13.7], [1.86, .958, .958, 1.86]).astype('f')
    end = np.minimum(20.-x, z+14.4)
    wall = np.minimum(end, np.maximum(np.minimum(1.86-abs(x), 9.36-z),
                                      np.minimum(width-abs(z-7.5), x)))
    pipe = np.maximum(np.hypot(x+1.66, y-1.95)-.119, z-9.1)
    bend = np.maximum(np.hypot(z-9.16, y-1.95)-.119, np.maximum(x-4.5, -1.73-x))
    rear = np.maximum(np.hypot(z-5.84, y-1.905)-.119, 13.65-x)
    pipe = np.minimum(pipe, np.minimum(bend, rear))
    top = y > 2.18
    a, b, c = x[top], y[top], z[top]
    # Clearance envelopes include the ceiling pipe collars and lamp guard.
    ducts = np.full_like(y, 10.)
    lines = [np.hypot(a+1.37-i*.166, b-2.645)-(.078 if i%2 == 0 else .053) for i in range(4)]
    lines += [np.hypot(c-7.1-i*.223, b-2.635)-.079 for i in range(3)]
    ducts[top] = np.minimum.reduce(lines)
    lamps = np.full_like(y, 10.)
    near = np.full_like(a, 10.)
    for lx, ly, lz in LAMPS:
        d = np.maximum(np.hypot(a-lx, c-lz)-.119, ly-b-.132)
        np.minimum(near, d, out=near)
    lamps[top] = near
    return y, wall, pipe, 2.77-y, ducts, lamps


def frames(path=CACHE/'poses.bin', labels=None):
    if labels is None:
        labels = read_glb()[0]
    with Path(path).open('rb') as f:
        names = f.readline().decode().strip().split(',')
        data = np.fromfile(f, '<f').reshape(-1, len(names)*4+1, 3)
    ids = [names.index(k) for k in labels]
    return labels, data[:, 0], data[:, 1:].reshape(-1, len(names), 4, 3)[:, ids]


def evaluate(path, limit, output):
    labels, bind, j, w = read_glb()
    _, root, animation = frames(path, labels)
    stride = 1 if len(animation) > 1000 else 6
    v = np.hstack((bind, np.ones((len(bind), 1), dtype='f')))
    # Each row has up to four entries per influenced bone. This is equivalent
    # to linear blend skinning, without gathering a huge matrix on every tick.
    indices = j[:, :, None].astype('i')*4 + np.arange(4, dtype='i')
    skin = csr_matrix(((v[:, None]*w[:, :, None]).ravel(), indices.ravel(),
                       np.arange(0, 16*len(v)+1, 16, dtype='i')), shape=(len(v), len(labels)*4))
    skin.eliminate_zeros()
    strongest = j[np.arange(len(v)), w.argmax(1)]
    parts = ['Belly' if label.startswith(('Tissue', 'Spine')) else
             label[:2] if label.startswith('A') else 'Head' for label in labels]
    label_ids = np.unique(parts)
    group = np.searchsorted(label_ids, parts)[strongest]
    worst = np.zeros((len(animation), len(label_ids), len(SURFACES)), dtype='f')
    total = np.zeros((len(animation), len(SURFACES), 4), dtype='i')
    hit = np.zeros_like(worst, dtype='i')
    clearance = np.full(len(SURFACES), np.inf)
    for step, transform in enumerate(animation):
        p = skin @ transform.reshape(-1, 3)
        if not np.isfinite(p).all():
            raise ValueError(f'Invalid skin position on tick {step*stride+1}')
        for k, d in enumerate(distances(p)):
            min_d = d.min()
            clearance[k] = min(clearance[k], min_d)
            if min_d >= .0:
                continue
            ii = np.flatnonzero(d < 0.)
            total[step, k] = [(d[ii] < -e).sum() for e in [.001, .01, .025, .05]]
            for tag in np.unique(group[ii]):
                ids = ii[group[ii] == tag]
                index = ids[d[ids].argmin()]
                worst[step, tag, k] = -d[index]
                hit[step, tag, k] = strongest[index]
    print('Samples', len(animation), 'Vertices', len(bind), 'Checks', len(bind)*len(animation))
    for k, collider in enumerate(SURFACES):
        print('%s signed clearance %.2f mm' % (collider, 1000*clearance[k]),
              'deeper than 1, 10, 25 and 50 mm:', total[:, k].sum(0))
        for tag, key in enumerate(label_ids):
            sample = worst[:, tag, k]
            if sample.max() < .0001:
                continue
            i = sample.argmax()
            print('%7s p50/95/max mm' % key, (1000*np.quantile(sample, [.5, .95, 1.])).round(2),
                  'at tick %d' % (i*stride+1), root[i].round(2), labels[hit[i, tag, k]])
    np.savez(output, worst=worst, hit=hit, total=total, labels=label_ids, roots=root, clearance=clearance)
    if -clearance.min()*1000 > limit:
        raise SystemExit(f'Penetration exceeds the specified {limit:g} mm')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--poses', type=Path, default=CACHE/'poses.bin')
    parser.add_argument('--output', type=Path, default=CACHE/'skin_audit.npz')
    parser.add_argument('--limit-mm', type=float, default=20.)
    args = parser.parse_args()
    evaluate(args.poses, args.limit_mm, args.output)
