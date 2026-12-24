"""Contact correction for the Cransh Idle pistol hold, in the mounted frame.

Each hand takes a rigid offset from the native pose. Each row for a digit is
the spread at its base about local X and the three local Z hinge angles,
all in degrees relative to Idle.
"""
import numpy as np
from scipy.spatial.transform import Rotation

from fps_source import mounted


# Rotation vector in degrees and translation in metres, relative to the gun.
_SUPPORT_ROTATION = (6.866223, 1.209634, -12.359431)
_SUPPORT_OFFSET = (0.004100567, -0.025226950, 0.010274262)
_SUPPORT = (
    (-1.279179, -3.020554, -8.764710, -12.887366),
    (2.632442, 1.090294, -5.623595, -7.152120),
    (1.828599, 5.336625, -20.190501, -13.434805),
    (-1.274505, 12.566560, -19.459753, -9.683911),
    (-3.021226, 5.956562, -8.172665, -3.472765),
)
_SHOOTING_ROTATION = (-1.5721505, -5.5121535, 8.0000000)
_SHOOTING_OFFSET = (0.004624642, -0.001686298, -0.004251677)
_SHOOTING = (
    (-6.8445527, 14.7000000, 13.7071280, -11.5000000),
    (-1.2378127, -6.3080609, 10.7066425, 21.9409209),
    (3.1509530, -5.1887332, -6.9700714, 17.7386259),
    (9.0614526, 26.9145124, -12.9005350, 7.4436111),
)
_INDEX = (-7.4000000, 1.4000000, -13.6353670, 19.0000000)
_PULL = (-7.4000000, 1.0165486, -16.1661460, 17.3895043)


def _finger(frame, first, angles):
    spread, *flex = angles
    for i, angle in enumerate(flex):
        if not angle and (i or not spread):
            continue
        joint = first + i
        change = np.eye(4)
        change[:3, :3] = Rotation.from_euler(
            "XZ", (spread if i == 0 else 0., angle), degrees=True
        ).as_matrix()
        # Move the remaining chain with this joint, including its endpoint.
        pivot = frame[joint]
        turn = pivot @ change @ np.linalg.inv(pivot)
        frame[joint:first+4] = turn @ frame[joint:first+4]


def grips(s):
    """Provide only the hand poses. The caller drives the trigger and arm IK."""
    frame = mounted(s, s.pose("Idle"))
    move = np.eye(4)
    move[:3, :3] = Rotation.from_rotvec(_SUPPORT_ROTATION, degrees=True).as_matrix()
    move[:3, 3] = _SUPPORT_OFFSET
    frame[28:53] = move @ frame[28:53]
    for first, angles in zip((30, 35, 40, 45, 49), _SUPPORT):
        _finger(frame, first, angles)

    move[:3, :3] = Rotation.from_rotvec(_SHOOTING_ROTATION, degrees=True).as_matrix()
    move[:3, 3] = _SHOOTING_OFFSET
    frame[56:81] = move @ frame[56:81]
    for first, angles in zip((63, 68, 73, 77), _SHOOTING):
        _finger(frame, first, angles)

    # Trigger pivot (-.0004, -.034, -.1021), full travel -.18 rad about X.
    pull = frame.copy()
    _finger(frame, 58, _INDEX)
    _finger(pull, 58, _PULL)
    return {"Grip": frame, "PistolPull": pull}
