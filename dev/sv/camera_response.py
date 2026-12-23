#!/usr/bin/env python3
"""How the camera answers the right stick, as measured on recorded hand drives.

Fitted on 326 frame steps with the stick off centre in three drives whose stick was
recorded. The camera turns about 0.18 s after the stick moves as seen in the recording
(game, capture and encoding delay together). It turns at a speed that follows the stick's
deflection, a little faster than in proportion when the deflection is small. Tilt also
depends on where the camera already is: quick when level, stopped near 47 degrees down.
"""

from typing import Tuple

import numpy as np

# Seconds from a stick change to the picture showing it.
PICTURE_LAG_S = 0.18
DEFLECTION = np.array([0.0, 0.15, 0.3, 0.5, 0.7, 0.85, 1.0])
YAW_RATE = np.array([0.0, 13.8, 29.4, 42.9, 53.4, 65.0, 77.3])  # degrees per second
TILT_RATE = np.array([0.0, 14.5, 27.0, 41.0, 50.5, 63.0, 81.0])  # at TILT_KNOTS[2]
TILT_KNOTS = np.array([-20.0, 0.0, 12.0, 24.0, 36.0, 45.0])
TILT_FACTOR = np.array([1.5, 1.5, 1.5, 1.0, 0.6, 0.1])
MAX_TILT_DEG = 47.0


def yaw_rate(right_x):
    """Camera turn in degrees per second, right positive."""
    return np.sign(right_x) * np.interp(np.abs(right_x), DEFLECTION, YAW_RATE)


def tilt_rate(right_y, tilt_deg):
    """Camera tilt in degrees per second, down positive; pushing the stick up looks up."""
    base = -np.sign(right_y) * np.interp(np.abs(right_y), DEFLECTION, TILT_RATE)
    return base * np.interp(tilt_deg, TILT_KNOTS, TILT_FACTOR)


def right_x_for(rate):
    """Deflection that turns the camera at `rate`; held at full when it asks for more."""
    return np.sign(rate) * np.interp(np.abs(rate), YAW_RATE, DEFLECTION)


def right_y_for(rate, tilt_deg):
    base = np.abs(rate) / np.interp(tilt_deg, TILT_KNOTS, TILT_FACTOR)
    return -np.sign(rate) * np.interp(base, TILT_RATE, DEFLECTION)


def camera_path(
    dt: np.ndarray, right_x: np.ndarray, right_y: np.ndarray, tilt0: float
) -> Tuple[np.ndarray, np.ndarray]:
    """Yaw turned and tilt reached at the end of each step of `dt` seconds."""
    yaw = np.cumsum(yaw_rate(right_x) * dt)
    tilt = np.empty(len(dt))
    now = tilt0
    for k in range(len(dt)):
        if right_y[k]:
            moved = now + float(tilt_rate(right_y[k], now)) * dt[k]
            now = min(moved, max(now, MAX_TILT_DEG))
        tilt[k] = now
    return yaw, tilt
