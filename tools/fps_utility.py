"""Cransh left lamp and right knife holds in the gallery item frames.

The wrist has a rigid world transform. Finger angles are relative to Idle.
For each digit the first angle is base abduction around local X. The other
three are flexion around local Z, the hinge used by the source animation.
All positions are metres and angles are degrees.
"""
import numpy as np
from scipy.spatial.transform import Rotation

from fps_source import mounted


# Hand node, wrist, XYZ Euler angles, then index through little and thumb.
_POSES = {
    "LanternHand": (
        28, (-0.1480428, -0.0121398, 0.1585346), (-12.95713, -2.87952, -105.54869),
        (
            (-5.92416, -2.34406, 2.62999, -12.41989),
            (-3.19171, 15.28827, 1.78461, -0.15576),
            (-3.41169, 14.65708, -3.62920, -16.54585),
            (4.98016, 15.86225, -5.73325, 10.80246),
            (-36.21769, 18.18614, -3.94854, 16.31597),
        ),
    ),
    "Knife": (
        56, (0.1577885, 0.0006642, 0.1101362), (-14.09841, -15.34557, 111.37873),
        (
            (0.85066, -7.25512, -27.84728, 4.02580),
            (2.49029, 7.20246, 12.64831, 7.74388),
            (5.67347, -0.11153, 11.88216, -8.95758),
            (12.37519, 1.95809, -1.45803, -8.20368),
            (-20.65104, -13.27506, 13.15533, 5.11240),
        ),
    ),
}


def grips(s):
    """Return full mounted poses, replacing only the requested hand subtree."""
    idle = mounted(s, s.pose("Idle"))
    poses = {}
    for label, (hand, wrist, orientation, changes) in _POSES.items():
        frame = idle.copy()
        frame[hand, :3, 3] = wrist
        frame[hand, :3, :3] = Rotation.from_euler("xyz", orientation, degrees=True).as_matrix()
        # The four metacarpals and all terminal nodes keep their native pose.
        deltas = {}
        for offset, (spread, *flex) in zip((2, 7, 12, 17, 21), changes):
            for i, angle in enumerate(flex):
                axes = [spread if i == 0 else 0., angle]
                deltas[hand+offset+i] = Rotation.from_euler("XZ", axes, degrees=True).as_matrix()
        for i in range(hand+1, hand+25):
            parent = s.parent[i]
            local = np.linalg.solve(idle[parent], idle[i])
            if i in deltas:
                local[:3, :3] = local[:3, :3] @ deltas[i]
            frame[i] = frame[parent] @ local
        poses[label] = frame
    return poses
