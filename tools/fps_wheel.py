"""Cransh's two-hand revolver grip in the weapon's coordinate system."""
import numpy as np
from scipy.spatial.transform import Rotation

from fps_source import mounted


# Rigid offset from the native pistol pose, in metres and degrees. The
# five rows, from index through little finger and thumb, give base spread
# about local X followed by flexion at the three local Z hinges.
_LEFT = (
    (-.00425903, .01601872, .06524323), (7.791443, 4.518221, -7.985254),
    (
        (-3.117735, -9.357135, -8.072775, -.641982),
        (.969213, -1.171621, .737806, -4.098724),
        (.532352, -6.420344, 2.651386, 7.468374),
        (1.157159, 1.909978, -1.192019, -.994018),
        (-2.426951, 2.464895, -2.462668, -1.125935),
    ),
)
_RIGHT = (
    (.02032238, .02240002, .06598060), (-4.052658, 5.709276, -4.978955),
    (
        (1.336092, 3.717016, 7.083130, .392815),
        (-1.426964, 6.715545, 15.126454, 4.401480),
        (-.078043, 4.451111, 4.120401, .789661),
        (2.102994, -14.348093, -15.458787, -1.544713),
        (-3.461071, 2.168240, 2.672557, 2.359603),
    ),
)


# Leave room for the wrist's small elastic displacement during recoil.
# This pose follows the trigger through its full -0.12 radian travel.
_PULL = (1.217113, 3.874652, 5.825656, -.585775)

# The firing thumb lifts clear of the rounds and the loader button.
_RAISED = (14.70169, 19.98723, *_RIGHT[2][-1][2:])

# Left-hand poses relative to the closed cylinder. In the runtime pose
# the whole wrist follows the rear face on the swinging crane.
_RELOAD = {
    'WheelLatch': (
        (-.04971368, .06086067, .03257035), (6.05052, -35.84882, -23.46772),
        (
            (-1.60724, -10.72751, 7.32638, 12.77231),
            (2.23319, -5.40128, 16.97919, .80123),
            (-.17804, -12.43507, 6.38986, 7.46837),
            (1.88343, 1.99922, -1.44455, .52323),
            (-19.74078, 24.30334, -11.73996, -6.88241),
        ),
    ),
    'WheelRim': (
        (-.04528500, .06251596, .01851924), (3.07500, -34.40664, -21.36839),
        (
            (-2.74211, -11.17268, 11.47171, 9.43223),
            (2.50585, -7.44845, 2.24928, -4.09872),
            (.05636, -10.17264, 4.38975, 7.46837),
            (1.70371, 3.51290, -1.45625, -.99402),
            (-13.03517, 14.10710, -5.50597, -2.88751),
        ),
    ),
    'WheelEject': (
        (-.04440827, .04326762, .00899751), (27.84302, -11.83282, 14.21506),
        (
            (-1.43761, -24.87019, -22.29447, -1.36537),
            (.96923, -1.17252, .73787, -4.09872),
            (-.12558, -12.60973, 5.98411, 7.46837),
            (1.99625, 4.85700, -1.60168, -.99402),
            (-6.07978, 5.44603, -.60182, .27826),
        ),
    ),
    'WheelLoader': (
        (-.05081738, .09110309, -.00522462), (-34.71448, -39.42164, -10.75388),
        (
            (-4.01070, -4.23989, 11.66260, -13.17803),
            (3.70366, 6.04650, 19.01314, -3.73474),
            (.75606, -13.62260, 4.64409, 7.94796),
            (1.98648, 4.66283, -1.61145, -.99402),
            (-20.54529, 25.52707, -19.79969, -14.13906),
        ),
    ),
}


def _place(s, idle, frame, wrist, pose):
    offset, euler, fingers = pose
    mount = np.eye(4)
    mount[:3, :3] = Rotation.from_euler('XYZ', euler, degrees=True).as_matrix()
    mount[:3, 3] = offset
    frame[wrist] = mount @ idle[wrist]
    nodes = np.arange(wrist + 1, wrist + 25)
    local = np.linalg.solve(idle[s.parent[nodes]], idle[nodes])
    for start, (spread, *flex) in zip((1, 6, 11, 16, 20), fingers):
        change = Rotation.from_euler('XZ', [(spread, flex[0]), (0., flex[1]),
                                             (0., flex[2])], degrees=True)
        local[start:start + 3, :3, :3] @= change.as_matrix()
    for node, transform in zip(nodes, local):
        frame[node] = frame[s.parent[node]] @ transform


def grips(s):
    """Return all native node matrices with just the two hand subtrees fitted."""
    idle = mounted(s, s.pose('Idle'))
    frame = idle.copy()
    _place(s, idle, frame, 28, _LEFT)
    _place(s, idle, frame, 56, _RIGHT)
    pull = frame.copy()
    _place(s, idle, pull, 56, (*_RIGHT[:2], (_PULL, *_RIGHT[2][1:])))
    poses = {'Wheel': frame, 'WheelPull': pull}
    raised = (*_RIGHT[:2], (*_RIGHT[2][:-1], _RAISED))
    for name, pose in _RELOAD.items():
        key = frame.copy()
        _place(s, idle, key, 28, pose)
        _place(s, idle, key, 56, raised)
        poses[name] = key
    return poses
