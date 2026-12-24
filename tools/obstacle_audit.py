"""Re-skin every frame and test it against every nearby moving part.

Run tests/obstacles.gd with --props --dense before this check. The C helper
compiles into a fresh temporary directory and needs a C99 compiler.
"""
from pathlib import Path
import argparse
import ctypes
import os
import subprocess
import tempfile

import numpy as np
from scipy.sparse import csr_matrix
from skin_audit import frames, read_glb, CACHE


def read_trace(prefix):
    labels, bind, joints, weights = read_glb()
    _, root, pose = frames(prefix.with_suffix('.bin'), labels)
    with open(str(prefix)+'-props.bin', 'rb') as f:
        names = f.readline().decode().strip().split(',')
        props = np.fromfile(f, '<f').reshape(len(pose), len(names), 5, 3)
    with open(str(prefix)+'-dents.bin', 'rb') as f:
        ids = np.array([int(k) for k in f.readline().strip().split(b',')], int)
        dents = np.fromfile(f, '<f').reshape(len(pose), len(ids), 31, 4)
    if np.any((dents[:, :, -1, 0] > 10) | (dents[:, :, -1, 0] < 0)):
        raise ValueError('bad fold count')
    if not all(np.isfinite(a).all() for a in (pose, root, props, dents)):
        raise ValueError('nonfinite recorded transform')
    v = np.hstack((bind, np.ones((len(bind), 1), dtype='f')))
    data = (v[:, None] * weights[:, :, None]).ravel()
    columns = (joints[:, :, None].astype('i') * 4 + np.arange(4, dtype='i')).ravel()
    rows = np.arange(0, 16 * len(v) + 1, 16, dtype='i')
    skin = csr_matrix((data, columns, rows), shape=(len(v), len(labels) * 4))
    skin.eliminate_zeros()
    strongest = joints[np.arange(len(v)), weights.argmax(1)]
    return labels, root, pose, names, props, ids, dents, skin, strongest


def run(prefix, probes, limit_mm):
    labels, root, pose, names, props, shells, dents, skin, strongest = read_trace(prefix)
    stats = np.zeros((len(pose), len(names), 6), 'f')
    folds = np.zeros((len(names), 31, 4), 'f')
    for t, xf in enumerate(pose):
        ids = np.flatnonzero((((props[t, :, 3] - root[t]) ** 2).sum(1) < 3.93**2))
        if not len(ids):
            continue
        folds[shells] = dents[t]
        parts = props[t, ids].copy()
        local = folds[ids].copy()
        mesh = skin @ xf.reshape(-1, 3)
        assert mesh.flags.c_contiguous and mesh.dtype == 'f'
        data = np.zeros((len(ids), 6), 'f')
        probes(mesh.ctypes.data, len(mesh), len(ids), parts.ctypes.data, local.ctypes.data, data.ctypes.data)
        stats[t, ids] = data
    np.save(str(prefix)+'-contacts.npy', stats)
    for k, name in enumerate(names):
        depths = stats[:, k, 0]
        if depths.max() < .001:
            continue
        t = depths.argmax()
        joint = labels[strongest[int(stats[t, k, 1])]]
        print(f'{name:21} {t+1:4} {depths[t]*1000:6.2f} mm near {joint:17}  >10 mm {sum(depths>.01):3} frames')
    worst = stats[:, :, 0].max(axis=1)*1000
    peak = float(worst.max())
    ok = peak <= limit_mm
    print(f'{"PASS" if ok else "FAIL"} {prefix.name} {len(pose)} ticks, {skin.shape[0]} vertices, '
          f'{len(names)} parts, worst {peak:.2f} mm, p99 {np.percentile(worst,99):.2f} mm, '
          f'{sum(worst>10)} frames over 10 mm')
    return ok


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('trials', nargs='*', default=['freight-a', 'freight-b'])
    parser.add_argument('--limit-mm', type=float, default=30)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        target = Path(tmp)/'probes.so'
        subprocess.run([os.environ.get('CC','cc'), '-O3', '-std=c99', '-shared', '-fPIC',
                        str(Path(__file__).with_name('prop_probe.c')), '-o', str(target), '-lm'], check=True)
        probes = ctypes.CDLL(str(target)).probes
        v, i = ctypes.c_void_p, ctypes.c_int
        probes.argtypes = [v, i, i, v, v, v]
        probes.restype = None
        result = [run(CACHE/'tests'/name, probes, args.limit_mm) for name in args.trials]
    return int(not all(result))


if __name__ == '__main__':
    raise SystemExit(main())
