#!/usr/bin/env python3
# harness: project
"""Inspect pixel statistics (RGB, HSV, luma) and color-range fractions on frames.

Replaces ad-hoc inline Python pixel-probe scripts when calibrating GamePilot
vision probes or inspecting captured frames.

Color scales:
  - RGB:  R, G, B in 0..255 (population mean and stddev)
  - HSV:  H in 0..360 deg, S in 0..100%, V in 0..100% (population mean and stddev)
  - Luma: BT.601 Y = 0.299*R + 0.587*G + 0.114*B in 0..255 (population mean and stddev)

Image loading uses Pillow (PIL) when installed (supporting PNG, JPEG, BMP, WebP,
etc.) and falls back to a built-in stdlib PNG decoder for 8-bit non-interlaced
PNGs when Pillow is unavailable.

Usage:
  python3 dev/lib/probe_frame.py frame.png --roi dialog=0.1,0.75,0.8,0.2
  python3 dev/lib/probe_frame.py run_dir/frames/ --roi 100,200,300,50 --hsv-range 350,15,50,100,40,100
  python3 dev/lib/probe_frame.py a.png b.png --rgb-range 200,255,200,255,200,255 --json
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
import math
from pathlib import Path
import struct
import sys
from typing import Any
import zlib

try:
    from PIL import Image as _PILImage
except ImportError:
    _PILImage = None  # type: ignore[assignment]

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
IMAGE_EXTENSIONS = frozenset({".png", ".jpg", ".jpeg", ".bmp", ".webp", ".tif", ".tiff"})

PNG_COLOR_TYPE_BPP = {
    0: 1,  # Grayscale
    2: 3,  # RGB
    3: 1,  # Indexed palette
    4: 2,  # Grayscale + Alpha
    6: 4,  # RGBA
}


class ProbeFrameError(ValueError):
    """Raised on invalid CLI arguments, ROI bounds, or unsupported images."""


@dataclass(frozen=True)
class RoiSpec:
    name: str
    x: float
    y: float
    w: float
    h: float
    normalized: bool


@dataclass(frozen=True)
class HsvRange:
    h_min: float
    h_max: float
    s_min: float
    s_max: float
    v_min: float
    v_max: float

    def as_list(self) -> list[float]:
        return [self.h_min, self.h_max, self.s_min, self.s_max, self.v_min, self.v_max]


@dataclass(frozen=True)
class RgbRange:
    r_min: int
    r_max: int
    g_min: int
    g_max: int
    b_min: int
    b_max: int

    def as_list(self) -> list[int]:
        return [self.r_min, self.r_max, self.g_min, self.g_max, self.b_min, self.b_max]


@dataclass(frozen=True)
class RgbImage:
    width: int
    height: int
    rgb: bytes


def _paeth_predictor(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa = abs(p - a)
    pb = abs(p - b)
    pc = abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def decode_png_rgb(data: bytes, source: str = "<bytes>") -> RgbImage:
    """Decode an 8-bit non-interlaced PNG into packed RGB bytes using stdlib only."""
    if not data.startswith(PNG_SIGNATURE):
        raise ProbeFrameError(f"Not a PNG file: {source}")

    pos = len(PNG_SIGNATURE)
    width = 0
    height = 0
    bit_depth = 0
    color_type = -1
    interlace = 0
    ihdr_seen = False
    palette = b""
    idat_parts: list[bytes] = []

    while pos + 8 <= len(data):
        chunk_len, chunk_type = struct.unpack(">I4s", data[pos : pos + 8])
        pos += 8
        chunk_end = pos + chunk_len
        if chunk_end + 4 > len(data):
            raise ProbeFrameError(f"Truncated PNG chunk {chunk_type!r} in {source}")
        chunk_data = data[pos:chunk_end]
        pos = chunk_end + 4  # skip CRC

        if chunk_type == b"IHDR":
            if len(chunk_data) != 13:
                raise ProbeFrameError(f"Invalid IHDR length in {source}")
            width, height, bit_depth, color_type, comp, flt, interlace = struct.unpack(
                ">IIBBBBB", chunk_data
            )
            if comp != 0 or flt != 0:
                raise ProbeFrameError(f"Unsupported PNG compression/filter method in {source}")
            ihdr_seen = True
        elif chunk_type == b"PLTE":
            palette = chunk_data
        elif chunk_type == b"IDAT":
            idat_parts.append(chunk_data)
        elif chunk_type == b"IEND":
            break

    if not ihdr_seen or width <= 0 or height <= 0:
        raise ProbeFrameError(f"Missing or empty IHDR in {source}")
    if bit_depth != 8 or interlace != 0 or color_type not in PNG_COLOR_TYPE_BPP:
        raise ProbeFrameError(
            f"Unsupported PNG format in {source} (bit_depth={bit_depth}, "
            f"color_type={color_type}, interlace={interlace}); install Pillow for full support"
        )
    if color_type == 3 and (len(palette) < 3 or len(palette) % 3 != 0):
        raise ProbeFrameError(f"Missing or invalid PLTE chunk in indexed PNG {source}")

    try:
        raw = zlib.decompress(b"".join(idat_parts))
    except zlib.error as exc:
        raise ProbeFrameError(f"Failed to decompress PNG data in {source}: {exc}") from exc

    bpp = PNG_COLOR_TYPE_BPP[color_type]
    stride = width * bpp
    expected = height * (stride + 1)
    if len(raw) < expected:
        raise ProbeFrameError(f"Truncated PNG image data in {source}")

    prev = bytearray(stride)
    out = bytearray(width * height * 3)
    out_pos = 0
    in_pos = 0

    for _ in range(height):
        flt_type = raw[in_pos]
        in_pos += 1
        scan = raw[in_pos : in_pos + stride]
        in_pos += stride
        cur = bytearray(stride)

        if flt_type == 0:
            cur[:] = scan
        elif flt_type == 1:
            for i in range(stride):
                left = cur[i - bpp] if i >= bpp else 0
                cur[i] = (scan[i] + left) & 0xFF
        elif flt_type == 2:
            for i in range(stride):
                cur[i] = (scan[i] + prev[i]) & 0xFF
        elif flt_type == 3:
            for i in range(stride):
                left = cur[i - bpp] if i >= bpp else 0
                cur[i] = (scan[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif flt_type == 4:
            for i in range(stride):
                left = cur[i - bpp] if i >= bpp else 0
                up = prev[i]
                up_left = prev[i - bpp] if i >= bpp else 0
                cur[i] = (scan[i] + _paeth_predictor(left, up, up_left)) & 0xFF
        else:
            raise ProbeFrameError(f"Unsupported PNG filter type {flt_type} in {source}")

        if color_type == 2:
            out[out_pos : out_pos + stride] = cur
            out_pos += stride
        elif color_type == 6:
            for i in range(0, stride, 4):
                out[out_pos] = cur[i]
                out[out_pos + 1] = cur[i + 1]
                out[out_pos + 2] = cur[i + 2]
                out_pos += 3
        elif color_type == 0:
            for val in cur:
                out[out_pos] = val
                out[out_pos + 1] = val
                out[out_pos + 2] = val
                out_pos += 3
        elif color_type == 4:
            for i in range(0, stride, 2):
                val = cur[i]
                out[out_pos] = val
                out[out_pos + 1] = val
                out[out_pos + 2] = val
                out_pos += 3
        elif color_type == 3:
            num_entries = len(palette) // 3
            for idx in cur:
                if idx >= num_entries:
                    raise ProbeFrameError(f"Palette index {idx} out of range in {source}")
                p_off = idx * 3
                out[out_pos] = palette[p_off]
                out[out_pos + 1] = palette[p_off + 1]
                out[out_pos + 2] = palette[p_off + 2]
                out_pos += 3

        prev = cur

    return RgbImage(width=width, height=height, rgb=bytes(out))


def load_rgb_image(path: Path, *, pil_image_mod: Any = _PILImage) -> RgbImage:
    """Load an image file as packed RGB bytes."""
    if not path.is_file():
        raise ProbeFrameError(f"Image file not found: {path}")

    if pil_image_mod is not None:
        try:
            with pil_image_mod.open(path) as img:
                rgb_img = img.convert("RGB")
                return RgbImage(
                    width=rgb_img.width,
                    height=rgb_img.height,
                    rgb=rgb_img.tobytes(),
                )
        except OSError as exc:
            raise ProbeFrameError(f"Failed to open image {path}: {exc}") from exc

    try:
        raw = path.read_bytes()
    except OSError as exc:
        raise ProbeFrameError(f"Failed to read {path}: {exc}") from exc

    if raw.startswith(PNG_SIGNATURE):
        return decode_png_rgb(raw, source=str(path))

    raise ProbeFrameError(
        f"Pillow (PIL) is required to decode non-PNG image '{path}'; "
        "install it with: pip install Pillow"
    )


def parse_roi(raw: str, index: int = 0) -> RoiSpec:
    """Parse '[name=]x,y,w,h' into an RoiSpec.

    If all four values are <= 1.0, coordinates are treated as normalised floats
    in 0.0..1.0. If any value is > 1.0, coordinates are treated as integer pixels.
    """
    text = raw.strip()
    if not text:
        raise ProbeFrameError("Empty --roi specification")

    if "=" in text:
        name, coords_str = text.split("=", 1)
        name = name.strip()
        if not name:
            raise ProbeFrameError(f"Empty ROI name in '{raw}'")
    else:
        name = f"roi_{index}"
        coords_str = text

    parts = [p.strip() for p in coords_str.split(",")]
    if len(parts) != 4:
        raise ProbeFrameError(f"ROI '{raw}' must have 4 comma-separated values: x,y,w,h")

    try:
        vals = [float(p) for p in parts]
    except ValueError as exc:
        raise ProbeFrameError(f"Invalid number in ROI '{raw}': {exc}") from exc

    if not all(math.isfinite(v) for v in vals):
        raise ProbeFrameError(f"Non-finite value in ROI '{raw}'")

    x, y, w, h = vals
    if x < 0.0 or y < 0.0 or w <= 0.0 or h <= 0.0:
        raise ProbeFrameError(f"ROI '{raw}' must have x,y >= 0 and w,h > 0")

    normalized = all(v <= 1.0 for v in vals)
    if not normalized:
        if any(not v.is_integer() for v in vals):
            raise ProbeFrameError(
                f"Pixel ROI '{raw}' (values > 1.0) must use integer coordinates"
            )

    return RoiSpec(name=name, x=x, y=y, w=w, h=h, normalized=normalized)


def resolve_roi_rect(roi: RoiSpec, width: int, height: int) -> tuple[int, int, int, int]:
    """Convert an RoiSpec into a clamped pixel rectangle (x0, y0, w, h)."""
    if roi.normalized:
        x0 = int(round(roi.x * width))
        y0 = int(round(roi.y * height))
        x1 = int(round((roi.x + roi.w) * width))
        y1 = int(round((roi.y + roi.h) * height))
    else:
        x0 = int(roi.x)
        y0 = int(roi.y)
        x1 = x0 + int(roi.w)
        y1 = y0 + int(roi.h)

    x0 = max(0, min(x0, width))
    y0 = max(0, min(y0, height))
    x1 = max(0, min(x1, width))
    y1 = max(0, min(y1, height))

    rect_w = x1 - x0
    rect_h = y1 - y0
    if rect_w <= 0 or rect_h <= 0:
        raise ProbeFrameError(
            f"ROI '{roi.name}' resolves to empty region on {width}x{height} image"
        )
    return x0, y0, rect_w, rect_h


def parse_hsv_range(raw: str) -> HsvRange:
    """Parse 'hmin,hmax,smin,smax,vmin,vmax' (H: 0..360, S/V: 0..100).

    Supports wrap-around hue when hmin > hmax (matches h >= hmin or h <= hmax).
    """
    parts = [p.strip() for p in raw.split(",")]
    if len(parts) != 6:
        raise ProbeFrameError(
            f"--hsv-range '{raw}' must have 6 values: hmin,hmax,smin,smax,vmin,vmax"
        )
    try:
        vals = [float(p) for p in parts]
    except ValueError as exc:
        raise ProbeFrameError(f"Invalid number in --hsv-range '{raw}': {exc}") from exc

    if not all(math.isfinite(v) for v in vals):
        raise ProbeFrameError(f"Non-finite value in --hsv-range '{raw}'")

    h_min, h_max, s_min, s_max, v_min, v_max = vals
    if not (0.0 <= h_min <= 360.0 and 0.0 <= h_max <= 360.0):
        raise ProbeFrameError(f"--hsv-range hue must be in 0..360: '{raw}'")
    if not (0.0 <= s_min <= s_max <= 100.0):
        raise ProbeFrameError(f"--hsv-range saturation must satisfy 0 <= smin <= smax <= 100: '{raw}'")
    if not (0.0 <= v_min <= v_max <= 100.0):
        raise ProbeFrameError(f"--hsv-range value must satisfy 0 <= vmin <= vmax <= 100: '{raw}'")

    return HsvRange(h_min=h_min, h_max=h_max, s_min=s_min, s_max=s_max, v_min=v_min, v_max=v_max)


def parse_rgb_range(raw: str) -> RgbRange:
    """Parse 'rmin,rmax,gmin,gmax,bmin,bmax' (each integer in 0..255)."""
    parts = [p.strip() for p in raw.split(",")]
    if len(parts) != 6:
        raise ProbeFrameError(
            f"--rgb-range '{raw}' must have 6 values: rmin,rmax,gmin,gmax,bmin,bmax"
        )
    try:
        vals = [int(p) for p in parts]
    except ValueError as exc:
        raise ProbeFrameError(f"Invalid integer in --rgb-range '{raw}': {exc}") from exc

    r_min, r_max, g_min, g_max, b_min, b_max = vals
    for label, lo, hi in (("R", r_min, r_max), ("G", g_min, g_max), ("B", b_min, b_max)):
        if not (0 <= lo <= hi <= 255):
            raise ProbeFrameError(
                f"--rgb-range {label} must satisfy 0 <= min <= max <= 255: '{raw}'"
            )

    return RgbRange(
        r_min=r_min, r_max=r_max, g_min=g_min, g_max=g_max, b_min=b_min, b_max=b_max
    )


def _mean_std(total: float, total_sq: float, count: int) -> tuple[float, float]:
    mean = total / count
    var = (total_sq / count) - (mean * mean)
    std = math.sqrt(var) if var > 0.0 else 0.0
    return mean, std


def probe_roi(
    image: RgbImage,
    roi: RoiSpec,
    *,
    hsv_range: HsvRange | None = None,
    rgb_range: RgbRange | None = None,
) -> dict[str, Any]:
    """Compute RGB, HSV, luma stats and optional range fractions for one ROI."""
    x0, y0, rect_w, rect_h = resolve_roi_rect(roi, image.width, image.height)
    count = rect_w * rect_h

    sum_r = sum_g = sum_b = 0.0
    sq_r = sq_g = sq_b = 0.0
    sum_h = sum_s = sum_v = 0.0
    sq_h = sq_s = sq_v = 0.0
    sum_luma = sq_luma = 0.0

    hsv_hits = 0
    rgb_hits = 0

    if hsv_range is not None:
        h_min = hsv_range.h_min
        h_max = hsv_range.h_max
        h_wrap = h_min > h_max
        s_min = hsv_range.s_min
        s_max = hsv_range.s_max
        v_min = hsv_range.v_min
        v_max = hsv_range.v_max
    else:
        h_min = h_max = s_min = s_max = v_min = v_max = 0.0
        h_wrap = False

    if rgb_range is not None:
        r_min = rgb_range.r_min
        r_max = rgb_range.r_max
        g_min = rgb_range.g_min
        g_max = rgb_range.g_max
        b_min = rgb_range.b_min
        b_max = rgb_range.b_max
    else:
        r_min = r_max = g_min = g_max = b_min = b_max = 0

    data = image.rgb
    row_stride = image.width * 3
    x_start_byte = x0 * 3
    x_end_byte = (x0 + rect_w) * 3
    v_scale = 100.0 / 255.0

    for row in range(y0, y0 + rect_h):
        base = row * row_stride
        for off in range(base + x_start_byte, base + x_end_byte, 3):
            r = data[off]
            g = data[off + 1]
            b = data[off + 2]

            sum_r += r
            sum_g += g
            sum_b += b
            sq_r += r * r
            sq_g += g * g
            sq_b += b * b

            luma = 0.299 * r + 0.587 * g + 0.114 * b
            sum_luma += luma
            sq_luma += luma * luma

            mx = r if r >= g and r >= b else (g if g >= b else b)
            mn = r if r <= g and r <= b else (g if g <= b else b)
            v = mx * v_scale
            diff = mx - mn
            if diff == 0:
                h = 0.0
                s = 0.0
            else:
                s = (diff / mx) * 100.0
                if mx == r:
                    h = (60.0 * ((g - b) / diff)) % 360.0
                elif mx == g:
                    h = (60.0 * ((b - r) / diff) + 120.0) % 360.0
                else:
                    h = (60.0 * ((r - g) / diff) + 240.0) % 360.0

            sum_h += h
            sum_s += s
            sum_v += v
            sq_h += h * h
            sq_s += s * s
            sq_v += v * v

            if hsv_range is not None:
                if s_min <= s <= s_max and v_min <= v <= v_max:
                    if (h >= h_min or h <= h_max) if h_wrap else (h_min <= h <= h_max):
                        hsv_hits += 1

            if rgb_range is not None:
                if r_min <= r <= r_max and g_min <= g <= g_max and b_min <= b <= b_max:
                    rgb_hits += 1

    r_mean, r_std = _mean_std(sum_r, sq_r, count)
    g_mean, g_std = _mean_std(sum_g, sq_g, count)
    b_mean, b_std = _mean_std(sum_b, sq_b, count)
    h_mean, h_std = _mean_std(sum_h, sq_h, count)
    s_mean, s_std = _mean_std(sum_s, sq_s, count)
    v_mean, v_std = _mean_std(sum_v, sq_v, count)
    luma_mean, luma_std = _mean_std(sum_luma, sq_luma, count)

    result: dict[str, Any] = {
        "name": roi.name,
        "rect": [x0, y0, rect_w, rect_h],
        "pixels": count,
        "rgb": {
            "mean": [round(r_mean, 2), round(g_mean, 2), round(b_mean, 2)],
            "stddev": [round(r_std, 2), round(g_std, 2), round(b_std, 2)],
        },
        "hsv": {
            "mean": [round(h_mean, 2), round(s_mean, 2), round(v_mean, 2)],
            "stddev": [round(h_std, 2), round(s_std, 2), round(v_std, 2)],
        },
        "luma": {
            "mean": round(luma_mean, 2),
            "stddev": round(luma_std, 2),
        },
    }

    if hsv_range is not None:
        result["hsv_range"] = {
            "range": hsv_range.as_list(),
            "count": hsv_hits,
            "fraction": round(hsv_hits / count, 4),
        }

    if rgb_range is not None:
        result["rgb_range"] = {
            "range": rgb_range.as_list(),
            "count": rgb_hits,
            "fraction": round(rgb_hits / count, 4),
        }

    return result


def collect_image_paths(inputs: list[Path]) -> list[Path]:
    """Expand file and directory arguments into an ordered list of image paths."""
    paths: list[Path] = []
    for item in inputs:
        if item.is_file():
            paths.append(item)
        elif item.is_dir():
            direct = sorted(
                p for p in item.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_EXTENSIONS
            )
            if direct:
                paths.extend(direct)
            elif (item / "frames").is_dir():
                nested = sorted(
                    p
                    for p in (item / "frames").iterdir()
                    if p.is_file() and p.suffix.lower() in IMAGE_EXTENSIONS
                )
                if not nested:
                    raise ProbeFrameError(f"No image files found in {item / 'frames'}")
                paths.extend(nested)
            else:
                raise ProbeFrameError(f"No image files found in directory: {item}")
        else:
            raise ProbeFrameError(f"Input path does not exist: {item}")
    return paths


def probe_images(
    inputs: list[Path],
    rois: list[RoiSpec],
    *,
    hsv_range: HsvRange | None = None,
    rgb_range: RgbRange | None = None,
    pil_image_mod: Any = _PILImage,
) -> list[dict[str, Any]]:
    """Probe all resolved image paths across the given ROIs."""
    image_paths = collect_image_paths(inputs)
    effective_rois = rois or [
        RoiSpec(name="full", x=0.0, y=0.0, w=1.0, h=1.0, normalized=True)
    ]

    results: list[dict[str, Any]] = []
    for path in image_paths:
        img = load_rgb_image(path, pil_image_mod=pil_image_mod)
        roi_results = [
            probe_roi(img, roi, hsv_range=hsv_range, rgb_range=rgb_range)
            for roi in effective_rois
        ]
        results.append(
            {
                "path": str(path),
                "width": img.width,
                "height": img.height,
                "rois": roi_results,
            }
        )
    return results


def format_human(results: list[dict[str, Any]]) -> str:
    """Format probe results into readable text lines."""
    lines: list[str] = []
    for entry in results:
        lines.append(f"{entry['path']} ({entry['width']}x{entry['height']})")
        for roi in entry["rois"]:
            x0, y0, w, h = roi["rect"]
            rm = roi["rgb"]["mean"]
            rs = roi["rgb"]["stddev"]
            hm = roi["hsv"]["mean"]
            hs = roi["hsv"]["stddev"]
            lm = roi["luma"]["mean"]
            ls = roi["luma"]["stddev"]
            lines.append(f"  [{roi['name']}] rect=({x0},{y0},{w},{h}) px={roi['pixels']}")
            lines.append(
                f"    RGB (0..255)    : mean=({rm[0]:.2f}, {rm[1]:.2f}, {rm[2]:.2f}) "
                f"std=({rs[0]:.2f}, {rs[1]:.2f}, {rs[2]:.2f})"
            )
            lines.append(
                f"    HSV (360/100%)  : mean=({hm[0]:.2f}, {hm[1]:.2f}, {hm[2]:.2f}) "
                f"std=({hs[0]:.2f}, {hs[1]:.2f}, {hs[2]:.2f})"
            )
            lines.append(f"    Luma (BT.601)   : mean={lm:.2f} std={ls:.2f}")
            if "hsv_range" in roi:
                hr = roi["hsv_range"]
                lines.append(
                    f"    HSV range match : {hr['fraction']:.4f} ({hr['count']}/{roi['pixels']})"
                )
            if "rgb_range" in roi:
                rr = roi["rgb_range"]
                lines.append(
                    f"    RGB range match : {rr['fraction']:.4f} ({rr['count']}/{roi['pixels']})"
                )
    return "\n".join(lines)


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Inspect RGB (0..255), HSV (H: 0..360 deg, S/V: 0..100%), and BT.601 luma "
            "(0..255) pixel statistics over ROIs in one or more frames or a frames/ directory."
        )
    )
    parser.add_argument(
        "inputs",
        nargs="+",
        type=Path,
        help="Image file(s) (PNG/JPG/etc.) or a directory containing frames.",
    )
    parser.add_argument(
        "--roi",
        action="append",
        default=[],
        metavar="[NAME=]X,Y,W,H",
        help=(
            "Region of interest (repeatable). Normalised 0.0..1.0 when all values <= 1.0, "
            "or integer pixels when any value > 1.0. Defaults to full frame."
        ),
    )
    parser.add_argument(
        "--hsv-range",
        default=None,
        metavar="HMIN,HMAX,SMIN,SMAX,VMIN,VMAX",
        help=(
            "Report fraction of pixels matching HSV range (H: 0..360, S/V: 0..100). "
            "Wrap-around hue is supported when HMIN > HMAX."
        ),
    )
    parser.add_argument(
        "--rgb-range",
        default=None,
        metavar="RMIN,RMAX,GMIN,GMAX,BMIN,BMAX",
        help="Report fraction of pixels matching RGB range (0..255).",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        help="Emit machine-readable JSON instead of human-readable text.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_arg_parser()
    args = parser.parse_args(argv)
    try:
        rois = [parse_roi(spec, idx) for idx, spec in enumerate(args.roi)]
        hsv_range = parse_hsv_range(args.hsv_range) if args.hsv_range else None
        rgb_range = parse_rgb_range(args.rgb_range) if args.rgb_range else None
        results = probe_images(
            args.inputs,
            rois,
            hsv_range=hsv_range,
            rgb_range=rgb_range,
        )
    except ProbeFrameError as exc:
        print(f"probe_frame: {exc}", file=sys.stderr)
        return 2

    if args.json:
        print(json.dumps({"images": results}, indent=2))
    else:
        print(format_human(results))
    return 0


if __name__ == "__main__":
    sys.exit(main())
