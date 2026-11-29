#!/usr/bin/env python3
"""Use the real daemon, with video frames and its fake controller board."""

import os
import sys

args = iter(sys.argv[1:])
forwarded = []
for arg in args:
    if arg == "--hub":
        # The lifecycle tests open per-run watches on isolated ports.
        sys.exit(0)
    if arg == "--serial":
        next(args)
    elif arg == "--capture":
        next(args)
        forwarded.extend(["--replay", os.environ["GAMEPILOT_TEST_VIDEO"]])
    else:
        forwarded.append(arg)

daemon = os.environ["GAMEPILOT_TEST_DAEMON"]
os.execv(daemon, [daemon, *forwarded])
