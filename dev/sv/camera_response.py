#!/usr/bin/env python3
"""How the camera answers the right stick, as measured on recorded hand drives.

The camera turns about 0.18 s after the stick moves as seen in the recording (game,
capture and encoding delay together). Its speed is proportional to the push. The game
counts no push beyond a full one, so a stick held into a corner turns the camera only
0.71 times as fast each way as one held straight to the side.

Both speeds are fitted on three drives whose stick was recorded. The yaw speed agrees
with full circles timed on the console, which need no focal length (0.088 degrees per
ms), and is the same to the left and to the right. Tilt also depends on where the camera
already is: quick when level, stopped near 47 degrees down.
"""

from typing import Tuple

import numpy as np

# Seconds from a stick change to the picture showing it.
PICTURE_LAG_S = 0.18
FULL_YAW_RATE = 87.4  # degrees per second at a full push
FULL_TILT_RATE = 93.5  # the same, where TILT_FACTOR is 1
TILT_KNOTS = np.array([-20.0, 0.0, 12.0, 24.0, 36.0, 45.0])
TILT_FACTOR = np.array([1.5, 1.5, 1.5, 1.0, 0.6, 0.1])
MAX_TILT_DEG = 47.0
# A left stick pushed no further than this along one axis counts as not pushed along it: with
# the stick full ahead the player runs straight for a side push of 0.10 and at the stick's own
# angle, not a smaller one, from 0.11 on. So no run is between 0 and 6 degrees off ahead.
LEFT_DEAD_ZONE = 0.105


def counted_push(x, y):
    """The part of a push the game counts: a square stick reaches 1.41 in its corners."""
    full = np.maximum(1.0, np.hypot(x, y))
    return x / full, y / full


def counted_walk(x, y):
    """The left stick as the game counts it."""
    x, y = np.asarray(x, float), np.asarray(y, float)
    return np.where(np.abs(x) > LEFT_DEAD_ZONE, x, 0.0), np.where(np.abs(y) > LEFT_DEAD_ZONE, y, 0.0)


def yaw_rate(right_x):
    """Camera turn in degrees per second for a counted push, right positive."""
    return FULL_YAW_RATE * right_x


def tilt_rate(right_y, tilt_deg):
    """Camera tilt in degrees per second for a counted push, down positive; up looks up."""
    return -FULL_TILT_RATE * right_y * np.interp(tilt_deg, TILT_KNOTS, TILT_FACTOR)


def right_x_for(rate):
    """Push that turns the camera at `rate`; held at full when it asks for more."""
    return np.clip(rate / FULL_YAW_RATE, -1.0, 1.0)


def right_y_for(rate, tilt_deg):
    return np.clip(-rate / (FULL_TILT_RATE * np.interp(tilt_deg, TILT_KNOTS, TILT_FACTOR)), -1.0, 1.0)


def camera_path(
    dt: np.ndarray, right_x: np.ndarray, right_y: np.ndarray, tilt0: float
) -> Tuple[np.ndarray, np.ndarray]:
    """Yaw turned and tilt reached at the end of each step of `dt` seconds."""
    right_x, right_y = counted_push(right_x, right_y)
    yaw = np.cumsum(yaw_rate(right_x) * dt)
    tilt = np.empty(len(dt))
    now = tilt0
    for k in range(len(dt)):
        if right_y[k]:
            moved = now + float(tilt_rate(right_y[k], now)) * dt[k]
            now = min(moved, max(now, MAX_TILT_DEG))
        tilt[k] = now
    return yaw, tilt
