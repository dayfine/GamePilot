#!/usr/bin/env python3
"""Stitches SV in-game map tiles (sv_map_capture.py's folder) into a north-up
reference map at minimap scale, a binary PGM for Sv_readers.Minimap_position.

  python3 dev/maps/sv_map_stitch.py TILES_DIR --out MAP.pgm
      [--scale 0.462] [--mask X,Y,W,H]... [--min-ncc 0.5] [--max-residual 4]
      [--preview PREVIEW.png] [--compare REF.pgm]

TILES_DIR holds grid.json and the tiles it names (1080p PNG shots of the map
at its closest zoom, fixed north-up view). Each tile is cut to the map's
window (WINDOW), its fixed UI (MASKS, plus any --mask) left out, and every
pair of grid neighbours (left-right and up-down, so each grid square is a loop)
registered by masked zero-mean normalized cross-correlation (Padfield, "Masked
object registration in the Fourier domain", 2012) at half resolution with a
sub-pixel peak. The tile positions are the least-squares fit of all pairs;
pairs whose residual exceeds --max-residual native px are dropped and the fit
redone. The mosaic is each pixel's median over the tiles that see it, scaled
by --scale (the minimap is 0.462x the closest-zoom map, PR #648) and converted
to gray as the daemon's core.gray_pixels@1 does (OpenCV BGR2GRAY). Pixels no
tile sees are filled with the mosaic's mean (zero for a zero-mean NCC).

Prints each pair's NCC score and residual, each grid square's loop closure and
the coverage. --compare REF.pgm finds the mosaic on an existing reference map
(both at minimap scale) and prints the offset and NCC of their overlap.

Needs numpy and OpenCV (cv2).
"""

import argparse
import json
import os
import sys
import warnings

import cv2
import numpy as np

NATIVE_WIDTH = 1920
MINIMAP_SCALE = 0.462
REGISTRATION_SCALE = 0.5

# The map's window in a 1080p shot (x, y, w, h), inset about 40 px from the
# panel's edges (x 246 to 1680, y 198 to 875), where the map clamps markers for
# off-screen places.
WINDOW = (290, 240, 1340, 595)

# Fixed UI over the map in a 1080p shot (x, y, w, h), from console A's map
# frames: the ZL/ZR zoom pill, the left column (X pill, app icons, compass),
# the area or place name at the top, the centre cursor, and the view's toast
# ("Rotation Mode") at the bottom.
MASKS = [
    (270, 210, 250, 65),
    (270, 300, 130, 580),
    (700, 200, 520, 110),
    (800, 400, 320, 240),
    (780, 790, 360, 80),
]


def parse_box(text):
    parts = [int(v) for v in text.split(",")]
    if len(parts) != 4:
        raise argparse.ArgumentTypeError("a box is X,Y,W,H")
    return tuple(parts)


def window_mask(masks):
    """1 where the window shows map, 0 under the UI (window coordinates)."""
    wx, wy, ww, wh = WINDOW
    mask = np.ones((wh, ww), np.float32)
    for x, y, w, h in masks:
        x0, y0 = max(x - wx, 0), max(y - wy, 0)
        x1, y1 = min(x + w - wx, ww), min(y + h - wy, wh)
        if x0 < x1 and y0 < y1:
            mask[y0:y1, x0:x1] = 0
    return mask


def load_window(path):
    """The map window of a shot, gray, at native 1080p scale."""
    image = cv2.imread(path, cv2.IMREAD_COLOR)
    if image is None:
        sys.exit(f"cannot read {path}")
    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    if gray.shape[1] != NATIVE_WIDTH:
        factor = NATIVE_WIDTH / gray.shape[1]
        gray = cv2.resize(gray, None, fx=factor, fy=factor, interpolation=cv2.INTER_LINEAR)
    wx, wy, ww, wh = WINDOW
    return gray[wy : wy + wh, wx : wx + ww].astype(np.float32)


def masked_ncc(fixed, fixed_mask, moving, moving_mask):
    """NCC over the overlap for every shift d with moving(x) ~ fixed(x + d).

    Returns (ncc, overlap, shifts_y, shifts_x): arrays over the padded
    correlation, and the shift each row and column stands for."""
    hf, wf = fixed.shape
    hm, wm = moving.shape
    shape = (hf + hm - 1, wf + wm - 1)

    def spectrum(a):
        return np.fft.rfft2(a.astype(np.float64), shape)

    def corr(fa, fb):
        return np.fft.irfft2(fa * np.conj(fb), shape)

    f_m, m_m = spectrum(fixed_mask), spectrum(moving_mask)
    f1, m1 = spectrum(fixed * fixed_mask), spectrum(moving * moving_mask)
    f2, m2 = spectrum(fixed**2 * fixed_mask), spectrum(moving**2 * moving_mask)
    overlap = np.round(corr(f_m, m_m))
    safe = np.maximum(overlap, 1)
    sum_f, sum_m = corr(f1, m_m), corr(f_m, m1)
    var_f = corr(f2, m_m) - sum_f**2 / safe
    var_m = corr(f_m, m2) - sum_m**2 / safe
    cov = corr(f1, m1) - sum_f * sum_m / safe
    # Overlaps with a gray-level spread under 1 on either side score 0.
    textured = (var_f > safe) & (var_m > safe)
    ncc = np.where(textured, cov / np.sqrt(np.maximum(var_f * var_m, 1e-12)), 0)
    rows = np.arange(shape[0])
    cols = np.arange(shape[1])
    shifts_y = np.where(rows < hf, rows, rows - shape[0])
    shifts_x = np.where(cols < wf, cols, cols - shape[1])
    return ncc, overlap, shifts_y, shifts_x


def subpixel(values, i):
    """The parabola's peak offset around index i of a 1-D profile."""
    if i <= 0 or i >= len(values) - 1:
        return 0.0
    a, b, c = values[i - 1], values[i], values[i + 1]
    denom = a - 2 * b + c
    return 0.0 if abs(denom) < 1e-12 else 0.5 * (a - c) / denom


def best_shift(fixed, fixed_mask, moving, moving_mask, allowed, min_overlap):
    """The best (dy, dx, ncc) among shifts where allowed(dy, dx) holds."""
    ncc, overlap, sy, sx = masked_ncc(fixed, fixed_mask, moving, moving_mask)
    dy, dx = np.meshgrid(sy, sx, indexing="ij")
    valid = (overlap >= min_overlap) & allowed(dy, dx)
    if not valid.any():
        return None
    score = np.where(valid, ncc, -2)
    iy, ix = np.unravel_index(np.argmax(score), score.shape)
    fy = subpixel(ncc[:, ix], iy)
    fx = subpixel(ncc[iy, :], ix)
    return sy[iy] + fy, sx[ix] + fx, float(ncc[iy, ix])


class Tiles:
    """The grid's tiles, each at native and registration scale."""

    def __init__(self, folder, masks):
        with open(os.path.join(folder, "grid.json")) as f:
            self.grid = json.load(f)
        self.entries = self.grid["tiles"]
        self.mask = window_mask(masks)
        self.native = [load_window(os.path.join(folder, t["file"])) for t in self.entries]
        s = REGISTRATION_SCALE
        self.small = [cv2.resize(t, None, fx=s, fy=s, interpolation=cv2.INTER_AREA) for t in self.native]
        small_mask = cv2.resize(self.mask, None, fx=s, fy=s, interpolation=cv2.INTER_AREA)
        self.small_mask = (small_mask > 0.999).astype(np.float32)
        self.cell = {(t["col"], t["row"]): i for i, t in enumerate(self.entries)}


def register(tiles, a, b, allowed_native, min_ncc):
    """Shift of tile b's position from tile a's, native px, or None."""
    s = REGISTRATION_SCALE
    min_overlap = 0.1 * tiles.small_mask.sum()

    def allowed(dy, dx):
        return allowed_native(dy / s, dx / s)

    found = best_shift(tiles.small[a], tiles.small_mask, tiles.small[b], tiles.small_mask, allowed, min_overlap)
    if found is None or found[2] < min_ncc:
        return None, (found[2] if found else None)
    dy, dx, score = found
    return (dx / s, dy / s), score


def direction_rule(step, width, height):
    """Shifts a pan step can make: mostly along its axis, the right way."""
    sx, sy = step
    if sx != 0:
        return lambda dy, dx: (sx * dx > 0.05 * width) & (np.abs(dy) < 0.35 * height)
    return lambda dy, dx: (sy * dy > 0.05 * height) & (np.abs(dx) < 0.35 * width)


def near_rule(guess, tolerance):
    gx, gy = guess
    return lambda dy, dx: (np.abs(dx - gx) < tolerance) & (np.abs(dy - gy) < tolerance)


def chain_positions(tiles, min_ncc):
    """Positions from the capture order's consecutive pairs alone."""
    wh, ww = tiles.mask.shape
    positions = [np.zeros(2)]
    edges = []
    for a in range(len(tiles.entries) - 1):
        b = a + 1
        step = (tiles.entries[b]["col"] - tiles.entries[a]["col"], tiles.entries[a]["row"] - tiles.entries[b]["row"])
        shift, score = register(tiles, a, b, direction_rule(step, ww, wh), min_ncc)
        if shift is None:
            sys.exit(f"tiles {a} and {b} do not register (best NCC {score}); more overlap needed")
        positions.append(positions[a] + np.array(shift))
        edges.append((a, b, np.array(shift), score))
    return positions, edges


def grid_edges(tiles, positions, chained, min_ncc, tolerance):
    """The neighbour pairs the capture order did not register, near their guess."""
    done = {(a, b) for a, b, _, _ in chained}
    edges = list(chained)
    for (col, row), a in sorted(tiles.cell.items()):
        for other in ((col + 1, row), (col, row + 1)):
            b = tiles.cell.get(other)
            if b is None or (a, b) in done or (b, a) in done:
                continue
            guess = positions[b] - positions[a]
            shift, score = register(tiles, a, b, near_rule(guess, tolerance), min_ncc)
            if shift is None:
                print(f"pair {a}-{b}: no match near the guess (best NCC {score}), left out")
                continue
            edges.append((a, b, np.array(shift), score))
    return edges


def solve(count, edges):
    """Least-squares positions with tile 0 at the origin, and residuals."""
    rows = []
    rhs = []
    for a, b, shift, _ in edges:
        row = np.zeros(count)
        row[b], row[a] = 1, -1
        rows.append(row)
        rhs.append(shift)
    anchor = np.zeros(count)
    anchor[0] = 1
    rows.append(anchor)
    rhs.append(np.zeros(2))
    matrix = np.array(rows)
    if np.linalg.matrix_rank(matrix) < count:
        sys.exit("the registered pairs do not connect every tile")
    positions, *_ = np.linalg.lstsq(matrix, np.array(rhs), rcond=None)
    residuals = [float(np.linalg.norm(positions[b] - positions[a] - shift)) for a, b, shift, _ in edges]
    return positions, residuals


def fit(tiles, edges, max_residual):
    positions, residuals = solve(len(tiles.entries), edges)
    kept = [e for e, r in zip(edges, residuals) if r <= max_residual]
    for (a, b, _, _), r in zip(edges, residuals):
        if r > max_residual:
            print(f"pair {a}-{b}: residual {r:.1f} px over {max_residual}, dropped")
    if len(kept) < len(edges):
        positions, residuals = solve(len(tiles.entries), kept)
    return positions, kept, residuals


def report(tiles, positions, edges, residuals):
    for (a, b, shift, score), r in zip(edges, residuals):
        print(f"pair {a:2d}-{b:2d}: shift ({shift[0]:7.1f}, {shift[1]:7.1f}) ncc {score:.3f} residual {r:.2f} px")
    by_pair = {(a, b): shift for a, b, shift, _ in edges}
    by_pair.update({(b, a): -shift for a, b, shift, _ in edges})
    closures = []
    for (col, row), a in sorted(tiles.cell.items()):
        loop = [a] + [tiles.cell.get(c) for c in ((col + 1, row), (col + 1, row + 1), (col, row + 1))]
        pairs = list(zip(loop, loop[1:] + loop[:1]))
        if None in loop or any(p not in by_pair for p in pairs):
            continue
        error = np.linalg.norm(sum(by_pair[p] for p in pairs))
        closures.append(error)
        print(f"square at col {col} row {row}: loop closure {error:.2f} px")
    if residuals:
        print(f"residuals: median {np.median(residuals):.2f} px, max {max(residuals):.2f} px (native)")
    if closures:
        print(f"loop closure: max {max(closures):.2f} px over {len(closures)} squares")


def render(tiles, positions, scale):
    """The median mosaic at the given scale (float32, NaN where unseen)."""
    origin = positions.min(axis=0)
    wh, ww = tiles.mask.shape
    extent = positions.max(axis=0) - origin + np.array([ww, wh])
    width, height = int(np.ceil(extent[0] * scale)), int(np.ceil(extent[1] * scale))
    layers = []
    for tile, position in zip(tiles.native, positions):
        x, y = (position - origin) * scale
        x0, y0 = int(np.floor(x)), int(np.floor(y))
        small = cv2.resize(tile, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)
        small_mask = cv2.resize(tiles.mask, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)
        shift = np.float32([[1, 0, x - x0], [0, 1, y - y0]])
        size = (small.shape[1] + 1, small.shape[0] + 1)
        moved = cv2.warpAffine(small, shift, size, flags=cv2.INTER_LINEAR)
        moved_mask = cv2.warpAffine(small_mask, shift, size, flags=cv2.INTER_LINEAR)
        layer = np.where(moved_mask > 0.999, moved, np.nan).astype(np.float32)
        layers.append((x0, y0, layer))
    mosaic = np.full((height, width), np.nan, np.float32)
    band = 64
    for top in range(0, height, band):
        bottom = min(top + band, height)
        stack = []
        for x0, y0, layer in layers:
            lh, lw = layer.shape
            if y0 >= bottom or y0 + lh <= top:
                continue
            piece = np.full((bottom - top, width), np.nan, np.float32)
            ys, ye = max(top, y0), min(bottom, y0 + lh)
            xe = min(width, x0 + lw)
            piece[ys - top : ye - top, x0:xe] = layer[ys - y0 : ye - y0, : xe - x0]
            stack.append(piece)
        if stack:
            with warnings.catch_warnings():
                warnings.simplefilter("ignore", RuntimeWarning)  # all-NaN columns
                mosaic[top:bottom] = np.nanmedian(np.stack(stack), axis=0)
    return mosaic


def write_pgm(path, image):
    height, width = image.shape
    with open(path, "wb") as f:
        f.write(f"P5\n{width} {height}\n255\n".encode())
        f.write(image.astype(np.uint8).tobytes())


def read_pgm(path):
    image = cv2.imread(path, cv2.IMREAD_UNCHANGED)
    if image is None:
        sys.exit(f"cannot read {path}")
    return image.astype(np.float32)


def compare(mosaic, seen, reference_path):
    """Where the mosaic sits on an existing reference map, and how well."""
    reference = read_pgm(reference_path)
    ones = np.ones_like(reference)
    found = best_shift(
        reference, ones, np.nan_to_num(mosaic), seen.astype(np.float32), lambda dy, dx: dy == dy, 2000
    )
    if found is None:
        print(f"compare: no overlap with {reference_path}")
        return
    dy, dx, score = found
    print(f"compare: mosaic (0, 0) is at ({dx:.1f}, {dy:.1f}) on {reference_path}, overlap NCC {score:.3f}")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("tiles_dir")
    parser.add_argument("--out", required=True, help="the PGM to write")
    parser.add_argument("--scale", type=float, default=MINIMAP_SCALE)
    parser.add_argument("--mask", type=parse_box, action="append", default=[], help="more UI to leave out, X,Y,W,H in 1080p")
    parser.add_argument("--min-ncc", type=float, default=0.5)
    parser.add_argument("--max-residual", type=float, default=4.0)
    parser.add_argument("--tolerance", type=float, default=80.0, help="native px around a grid pair's guess")
    parser.add_argument("--preview", help="also write the mosaic as PNG, unseen pixels black")
    parser.add_argument("--compare", help="an existing reference PGM to locate the mosaic on")
    args = parser.parse_args(argv)

    tiles = Tiles(args.tiles_dir, MASKS + args.mask)
    chained_positions, chained = chain_positions(tiles, args.min_ncc)
    edges = grid_edges(tiles, chained_positions, chained, args.min_ncc, args.tolerance)
    positions, edges, residuals = fit(tiles, edges, args.max_residual)
    report(tiles, positions, edges, residuals)

    mosaic = render(tiles, positions, args.scale)
    seen = ~np.isnan(mosaic)
    fill = float(np.nanmean(mosaic))
    out = np.clip(np.round(np.where(seen, mosaic, fill)), 0, 255)
    write_pgm(args.out, out)
    print(f"wrote {args.out}: {out.shape[1]}x{out.shape[0]}, {100 * seen.mean():.1f}% seen, scale {args.scale}")
    if args.preview:
        cv2.imwrite(args.preview, np.where(seen, out, 0).astype(np.uint8))
    if args.compare:
        compare(mosaic, seen, args.compare)
    return positions


if __name__ == "__main__":
    main()
