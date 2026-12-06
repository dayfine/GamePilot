#!/usr/bin/env python3
"""Captures a grid of overlapping SV map tiles for sv_map_stitch.py.

  python3 dev/maps/sv_map_capture.py --port PORT --cols C --rows R
      --pan-ms MS [--row-pan-ms MS] [--tilt 1.0] [--settle-ms 800]
      --out DIR [--dry-run]

Start state: SV's map open at its closest zoom (ZR until the zoom pill is
full) in the fixed north-up view, the map's centre cursor over the south-west
corner of the area. The tiles go row by row from the south, a serpentine:
row 0 west to east, row 1 east to west, and so on, each pan the left stick
tilted east, west or north for --pan-ms (--row-pan-ms between rows), then
--settle-ms still before the shot. sv_map_stitch.py registers every pair of
grid neighbours, so each grid square closes a loop.

Writes DIR/capture.ctl (the gamepilot ctl script) and DIR/grid.json (each
tile's file, column and row), then runs `$GAMEPILOT_CMD ctl --port PORT run
DIR/capture.ctl` (GAMEPILOT_CMD defaults to `gamepilot`; give it as a command line,
e.g. GAMEPILOT_CMD=src/_build/default/bin/gamepilot.exe after a build). --dry-run
writes the two files only. Never run it while a program drives the console.
"""

import argparse
import json
import os
import shlex
import subprocess
import sys


def serpentine(cols, rows):
    """(col, row) in capture order, row 0 the southernmost."""
    order = []
    for row in range(rows):
        cols_in_row = range(cols) if row % 2 == 0 else range(cols - 1, -1, -1)
        order.extend((col, row) for col in cols_in_row)
    return order


def stick_line(previous, cell, args):
    """The ctl line that pans from one grid cell to the next."""
    (pc, pr), (c, r) = previous, cell
    if r != pr:
        return f"stick 0 {args.tilt} --hold {args.row_pan_ms} --wait {args.settle_ms}"
    x = args.tilt if c > pc else -args.tilt
    return f"stick {x} 0 --hold {args.pan_ms} --wait {args.settle_ms}"


def plan(args, out_dir):
    """The ctl script's lines and grid.json's tiles."""
    order = serpentine(args.cols, args.rows)
    lines = [f"# {args.cols}x{args.rows} SV map tiles, serpentine from the south-west", f"wait {args.settle_ms}"]
    tiles = []
    for index, cell in enumerate(order):
        if index > 0:
            lines.append(stick_line(order[index - 1], cell, args))
        name = f"tile_{index:03d}_c{cell[0]}_r{cell[1]}.png"
        lines.append(f"shot {os.path.join(out_dir, name)}")
        tiles.append({"file": name, "col": cell[0], "row": cell[1]})
    return lines, tiles


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--port", type=int, required=True, help="the console's daemon port")
    parser.add_argument("--cols", type=int, required=True)
    parser.add_argument("--rows", type=int, required=True)
    parser.add_argument("--pan-ms", type=int, required=True, help="stick hold per east/west step")
    parser.add_argument("--row-pan-ms", type=int, help="stick hold per north step (default --pan-ms)")
    parser.add_argument("--tilt", type=float, default=1.0, help="stick tilt, 0..1")
    parser.add_argument("--settle-ms", type=int, default=800, help="still time before each shot")
    parser.add_argument("--out", required=True, help="folder for the tiles (created)")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)
    if args.row_pan_ms is None:
        args.row_pan_ms = args.pan_ms
    if args.cols < 1 or args.rows < 1 or args.cols * args.rows < 2:
        sys.exit("a grid needs at least two tiles")

    out_dir = os.path.abspath(args.out)
    if any(c.isspace() for c in out_dir):
        sys.exit("--out must have no spaces: a ctl script's shot takes one word")
    os.makedirs(out_dir, exist_ok=True)
    lines, tiles = plan(args, out_dir)
    script = os.path.join(out_dir, "capture.ctl")
    with open(script, "w") as f:
        f.write("\n".join(lines) + "\n")
    grid = {
        "cols": args.cols,
        "rows": args.rows,
        "pan_ms": args.pan_ms,
        "row_pan_ms": args.row_pan_ms,
        "tilt": args.tilt,
        "settle_ms": args.settle_ms,
        "tiles": tiles,
    }
    with open(os.path.join(out_dir, "grid.json"), "w") as f:
        json.dump(grid, f, indent=1)
    print(f"wrote {script} ({len(tiles)} tiles) and grid.json")
    if args.dry_run:
        return 0
    command = shlex.split(os.environ.get("GAMEPILOT_CMD", "gamepilot"))
    command += ["ctl", "--port", str(args.port), "--owner", "sv-map-capture", "run", script]
    return subprocess.call(command)


if __name__ == "__main__":
    sys.exit(main())
