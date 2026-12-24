"""Rays and turns of the game camera, which never rolls.

Axes are x right, y down, z ahead. Yaw is positive to the right, in degrees.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import video_odometry as vo


def level_rays(pts: np.ndarray) -> np.ndarray:
    """Pixels (N, 2) as rays (N, 3) of a level camera, z = 1."""
    return np.column_stack(
        [(pts[:, 0] - vo.CX) / vo.F_PX, (pts[:, 1] - vo.CY) / vo.F_PX, np.ones(len(pts))]
    )


def yaw_matrix(yaw_deg: float) -> np.ndarray:
    """Level rays of the second frame -> level rays of the first, after a right turn."""
    c, s = math.cos(math.radians(yaw_deg)), math.sin(math.radians(yaw_deg))
    return np.array([[c, 0.0, s], [0.0, 1.0, 0.0], [-s, 0.0, c]])
