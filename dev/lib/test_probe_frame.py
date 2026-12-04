#!/usr/bin/env python3
# harness: project
"""Unit tests for dev/lib/probe_frame.py."""
from __future__ import annotations

import contextlib
import io
import json
from pathlib import Path
import struct
import sys
import tempfile
import unittest
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parent))
import probe_frame  # noqa: E402


def _png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)


def encode_png(
    width: int,
    height: int,
    rows: list[bytes],
    *,
    color_type: int = 2,
    filter_type: int = 0,
    palette: bytes | None = None,
) -> bytes:
    """Encode an 8-bit non-interlaced PNG using stdlib only."""
    bpp = probe_frame.PNG_COLOR_TYPE_BPP[color_type]
    stride = width * bpp
    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)

    filtered = bytearray()
    prev = bytes(stride)
    for row in rows:
        assert len(row) == stride
        filtered.append(filter_type)
        if filter_type == 0:
            filtered.extend(row)
        elif filter_type == 1:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                filtered.append((row[i] - left) & 0xFF)
        elif filter_type == 2:
            for i in range(stride):
                filtered.append((row[i] - prev[i]) & 0xFF)
        elif filter_type == 3:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                filtered.append((row[i] - ((left + prev[i]) >> 1)) & 0xFF)
        elif filter_type == 4:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                up = prev[i]
                up_left = prev[i - bpp] if i >= bpp else 0
                pred = probe_frame._paeth_predictor(left, up, up_left)
                filtered.append((row[i] - pred) & 0xFF)
        else:
            raise ValueError(f"Unsupported filter_type {filter_type}")
        prev = row

    parts = [probe_frame.PNG_SIGNATURE, _png_chunk(b"IHDR", ihdr)]
    if palette is not None:
        parts.append(_png_chunk(b"PLTE", palette))
    parts.append(_png_chunk(b"IDAT", zlib.compress(bytes(filtered))))
    parts.append(_png_chunk(b"IEND", b""))
    return b"".join(parts)


def write_solid_rgb_png(path: Path, width: int, height: int, rgb: tuple[int, int, int]) -> None:
    row = bytes(rgb) * width
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(encode_png(width, height, [row] * height, color_type=2))


class ProbeFrameTest(unittest.TestCase):
    def test_solid_colors_rgb_hsv_luma(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            red_path = Path(tmp) / "red.png"
            green_path = Path(tmp) / "green.png"
            gray_path = Path(tmp) / "gray.png"
            write_solid_rgb_png(red_path, 4, 4, (255, 0, 0))
            write_solid_rgb_png(green_path, 4, 4, (0, 255, 0))
            write_solid_rgb_png(gray_path, 4, 4, (100, 100, 100))

            results = probe_frame.probe_images([red_path, green_path, gray_path], [])
            self.assertEqual(len(results), 3)

            red_roi = results[0]["rois"][0]
            self.assertEqual(red_roi["name"], "full")
            self.assertEqual(red_roi["rect"], [0, 0, 4, 4])
            self.assertEqual(red_roi["rgb"]["mean"], [255.0, 0.0, 0.0])
            self.assertEqual(red_roi["rgb"]["stddev"], [0.0, 0.0, 0.0])
            self.assertEqual(red_roi["hsv"]["mean"], [0.0, 100.0, 100.0])
            self.assertEqual(red_roi["hsv"]["stddev"], [0.0, 0.0, 0.0])
            self.assertAlmostEqual(red_roi["luma"]["mean"], 76.24, places=2)
            self.assertEqual(red_roi["luma"]["stddev"], 0.0)

            green_roi = results[1]["rois"][0]
            self.assertEqual(green_roi["hsv"]["mean"], [120.0, 100.0, 100.0])
            self.assertAlmostEqual(green_roi["luma"]["mean"], 149.68, places=2)

            gray_roi = results[2]["rois"][0]
            self.assertEqual(gray_roi["rgb"]["mean"], [100.0, 100.0, 100.0])
            self.assertEqual(gray_roi["hsv"]["mean"][0], 0.0)
            self.assertEqual(gray_roi["hsv"]["mean"][1], 0.0)
            self.assertAlmostEqual(gray_roi["hsv"]["mean"][2], 39.22, places=2)
            self.assertAlmostEqual(gray_roi["luma"]["mean"], 100.0, places=2)

    def test_split_image_normalized_and_pixel_rois(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            img_path = Path(tmp) / "split.png"
            # 8x4 image: left 4 cols pure red (255,0,0), right 4 cols pure blue (0,0,255)
            row = bytes((255, 0, 0)) * 4 + bytes((0, 0, 255)) * 4
            img_path.write_bytes(encode_png(8, 4, [row] * 4, color_type=2))

            rois = [
                probe_frame.parse_roi("left=0.0,0.0,0.5,1.0", 0),
                probe_frame.parse_roi("right=4,0,4,4", 1),
                probe_frame.parse_roi("0.0,0.0,1.0,1.0", 2),
            ]
            res = probe_frame.probe_images([img_path], rois)[0]

            left, right, full = res["rois"]
            self.assertEqual(left["name"], "left")
            self.assertEqual(left["rect"], [0, 0, 4, 4])
            self.assertEqual(left["rgb"]["mean"], [255.0, 0.0, 0.0])

            self.assertEqual(right["name"], "right")
            self.assertEqual(right["rect"], [4, 0, 4, 4])
            self.assertEqual(right["rgb"]["mean"], [0.0, 0.0, 255.0])
            self.assertEqual(right["hsv"]["mean"], [240.0, 100.0, 100.0])

            self.assertEqual(full["name"], "roi_2")
            self.assertEqual(full["rgb"]["mean"], [127.5, 0.0, 127.5])
            self.assertEqual(full["rgb"]["stddev"], [127.5, 0.0, 127.5])

    def test_hsv_range_wraparound_and_rgb_range(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            img_path = Path(tmp) / "quad.png"
            # 4 pixels in 1 row:
            #   (255, 0, 0)   -> H=0.0   (red)
            #   (255, 0, 20)  -> H=355.3 (crimson, wraps near 360)
            #   (0, 255, 0)   -> H=120.0 (green)
            #   (0, 0, 255)   -> H=240.0 (blue)
            row = bytes((255, 0, 0, 255, 0, 20, 0, 255, 0, 0, 0, 255))
            img_path.write_bytes(encode_png(4, 1, [row], color_type=2))

            # Wrap-around red range: H in [350..360] U [0..10]
            hsv_wrap = probe_frame.parse_hsv_range("350,10,50,100,50,100")
            rgb_green = probe_frame.parse_rgb_range("0,10,240,255,0,10")

            res = probe_frame.probe_images(
                [img_path], [], hsv_range=hsv_wrap, rgb_range=rgb_green
            )[0]["rois"][0]

            self.assertEqual(res["hsv_range"]["count"], 2)
            self.assertAlmostEqual(res["hsv_range"]["fraction"], 0.5, places=4)
            self.assertEqual(res["rgb_range"]["count"], 1)
            self.assertAlmostEqual(res["rgb_range"]["fraction"], 0.25, places=4)

            # Standard non-wrapping range: blue H in [230..250]
            hsv_blue = probe_frame.parse_hsv_range("230,250,50,100,50,100")
            res_blue = probe_frame.probe_images([img_path], [], hsv_range=hsv_blue)[0]["rois"][0]
            self.assertEqual(res_blue["hsv_range"]["count"], 1)
            self.assertAlmostEqual(res_blue["hsv_range"]["fraction"], 0.25, places=4)

    def test_directory_and_run_dir_inputs(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            run_dir = Path(tmp) / "run_001"
            frames_dir = run_dir / "frames"
            write_solid_rgb_png(frames_dir / "000001.png", 2, 2, (10, 20, 30))
            write_solid_rgb_png(frames_dir / "000002.png", 2, 2, (40, 50, 60))
            (frames_dir / "index.jsonl").write_text("{}\n", encoding="utf-8")

            # Passing frames/ directly
            res_frames = probe_frame.probe_images([frames_dir], [])
            self.assertEqual(len(res_frames), 2)
            self.assertEqual(res_frames[0]["rois"][0]["rgb"]["mean"], [10.0, 20.0, 30.0])
            self.assertEqual(res_frames[1]["rois"][0]["rgb"]["mean"], [40.0, 50.0, 60.0])

            # Passing parent run directory automatically finds frames/
            res_run = probe_frame.probe_images([run_dir], [])
            self.assertEqual(len(res_run), 2)

    def test_stdlib_png_decoder_filters_and_color_types(self) -> None:
        # Test all 5 PNG scanline filters (0..4) on a non-uniform 4x3 RGB image
        rows = [
            bytes((10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120)),
            bytes((15, 25, 35, 90, 80, 70, 10, 200, 50, 250, 10, 5)),
            bytes((0, 0, 0, 255, 255, 255, 128, 64, 32, 12, 34, 56)),
        ]
        expected_rgb = b"".join(rows)
        for flt in range(5):
            raw_png = encode_png(4, 3, rows, color_type=2, filter_type=flt)
            decoded = probe_frame.decode_png_rgb(raw_png, source=f"filter_{flt}.png")
            self.assertEqual((decoded.width, decoded.height), (4, 3))
            self.assertEqual(decoded.rgb, expected_rgb, msg=f"filter {flt} mismatch")

        # RGBA (color_type=6) drops alpha
        rgba_png = encode_png(2, 1, [bytes((10, 20, 30, 128, 40, 50, 60, 255))], color_type=6)
        decoded_rgba = probe_frame.decode_png_rgb(rgba_png)
        self.assertEqual(decoded_rgba.rgb, bytes((10, 20, 30, 40, 50, 60)))

        # Grayscale (color_type=0) expands to R=G=B
        gray_png = encode_png(2, 1, [bytes((77, 200))], color_type=0)
        self.assertEqual(probe_frame.decode_png_rgb(gray_png).rgb, bytes((77, 77, 77, 200, 200, 200)))

        # Grayscale + Alpha (color_type=4)
        ga_png = encode_png(2, 1, [bytes((55, 100, 99, 255))], color_type=4)
        self.assertEqual(probe_frame.decode_png_rgb(ga_png).rgb, bytes((55, 55, 55, 99, 99, 99)))

        # Indexed palette (color_type=3)
        palette = bytes((255, 0, 0, 0, 128, 255))
        idx_png = encode_png(2, 1, [bytes((0, 1))], color_type=3, palette=palette)
        self.assertEqual(probe_frame.decode_png_rgb(idx_png).rgb, bytes((255, 0, 0, 0, 128, 255)))

    def test_missing_pillow_error_for_non_png(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            fake_jpg = Path(tmp) / "frame.jpg"
            fake_jpg.write_bytes(b"\xff\xd8\xff\xe0dummyjpeg")
            with self.assertRaises(probe_frame.ProbeFrameError) as ctx:
                probe_frame.load_rgb_image(fake_jpg, pil_image_mod=None)
            self.assertIn("Pillow", str(ctx.exception))

    def test_validation_errors(self) -> None:
        for bad_roi in ("", "1,2,3", "0,0,0,1", "-0.1,0,0.5,0.5", "1.5,0,10,10", "=0,0,1,1"):
            with self.assertRaises(probe_frame.ProbeFrameError, msg=bad_roi):
                probe_frame.parse_roi(bad_roi)

        for bad_hsv in ("0,10,0,100,0", "0,400,0,100,0,100", "0,10,80,20,0,100", "0,10,0,100,-1,50"):
            with self.assertRaises(probe_frame.ProbeFrameError, msg=bad_hsv):
                probe_frame.parse_hsv_range(bad_hsv)

        for bad_rgb in ("0,255,0,255,0", "100,50,0,255,0,255", "0,256,0,255,0,255", "a,b,c,d,e,f"):
            with self.assertRaises(probe_frame.ProbeFrameError, msg=bad_rgb):
                probe_frame.parse_rgb_range(bad_rgb)

    def test_cli_human_json_and_error_exit(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            img_path = Path(tmp) / "sample.png"
            write_solid_rgb_png(img_path, 10, 10, (200, 100, 50))

            # JSON output
            buf_json = io.StringIO()
            with contextlib.redirect_stdout(buf_json):
                code = probe_frame.main(
                    [
                        str(img_path),
                        "--roi",
                        "center=0.2,0.2,0.6,0.6",
                        "--hsv-range",
                        "15,25,60,80,70,85",
                        "--rgb-range",
                        "190,210,90,110,40,60",
                        "--json",
                    ]
                )
            self.assertEqual(code, 0)
            payload = json.loads(buf_json.getvalue())
            roi = payload["images"][0]["rois"][0]
            self.assertEqual(roi["name"], "center")
            self.assertEqual(roi["rect"], [2, 2, 6, 6])
            self.assertEqual(roi["pixels"], 36)
            self.assertEqual(roi["hsv_range"]["fraction"], 1.0)
            self.assertEqual(roi["rgb_range"]["fraction"], 1.0)

            # Human output
            buf_human = io.StringIO()
            with contextlib.redirect_stdout(buf_human):
                code_h = probe_frame.main(
                    [str(img_path), "--roi", "box=2,2,4,4", "--rgb-range", "190,210,90,110,40,60"]
                )
            self.assertEqual(code_h, 0)
            text = buf_human.getvalue()
            self.assertIn("[box] rect=(2,2,4,4) px=16", text)
            self.assertIn("RGB (0..255)", text)
            self.assertIn("HSV (360/100%)", text)
            self.assertIn("Luma (BT.601)", text)
            self.assertIn("RGB range match : 1.0000 (16/16)", text)

            # Error exit code 2
            buf_err = io.StringIO()
            with contextlib.redirect_stderr(buf_err):
                code_err = probe_frame.main([str(Path(tmp) / "missing.png")])
            self.assertEqual(code_err, 2)
            self.assertIn("probe_frame:", buf_err.getvalue())


if __name__ == "__main__":
    unittest.main()
