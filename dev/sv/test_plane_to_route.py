#!/usr/bin/env python3
"""Unit tests for dev/sv/plane_to_route.py (segments format & trailing-turn post-pass)."""

from __future__ import annotations

import json
import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import plane_to_route as ptr


def _seg(rx: float, ms: int, t0: float = 0.0, ly: float = 1.0) -> dict:
    s = ptr._make_seg(
        rx=rx,
        ms=ms,
        t0_s=t0,
        t1_s=t0 + ms / 1000.0,
        start_xy=(0.0, t0),
        end_xy=(0.0, t0 + ms / 1000.0),
        yaw_deg=0.0,
    )
    s["stick"] = [0.0, float(ly), float(rx), 0.0, int(ms)]
    return s


class TestSegmentIntoArrowsTrailingTurns(unittest.TestCase):
    def test_moves_trailing_turn_to_next_arrow_start(self) -> None:
        # Arrow 1: 12s straight + 500ms right turn (= 12.5s <= 15s max)
        # Arrow 2: 12s straight (would overflow 15s max, forcing split right after turn)
        segs = [
            _seg(0.0, 12000, 0.0),
            _seg(1.0, 500, 12.0),
            _seg(0.0, 12000, 12.5),
        ]
        arrows = ptr.segment_into_arrows(segs, max_arrow_s=15.0, min_straight_s=3.5)
        self.assertEqual(len(arrows), 2)
        # Trailing turn must NOT remain at the end of arrows[0]
        self.assertEqual(arrows[0][-1]["rx"], 0.0)
        # It must be at the start of arrows[1]
        self.assertEqual(arrows[1][0]["rx"], 1.0)
        self.assertEqual(arrows[1][0]["ms"], 500)
        # Total duration preserved
        self.assertEqual(sum(s["ms"] for a in arrows for s in a), 24500)

    def test_moves_multiple_trailing_turns_preserving_order(self) -> None:
        segs = [
            _seg(0.0, 11000, 0.0),
            _seg(1.0, 400, 11.0),
            _seg(-1.0, 300, 11.4),
            _seg(0.0, 12000, 11.7),
        ]
        arrows = ptr.segment_into_arrows(segs, max_arrow_s=15.0, min_straight_s=3.5)
        self.assertEqual(len(arrows), 2)
        self.assertEqual(arrows[0][-1]["rx"], 0.0)
        self.assertEqual([(s["rx"], s["ms"]) for s in arrows[1][:2]], [(1.0, 400), (-1.0, 300)])

    def test_trailing_turn_on_final_arrow_is_kept(self) -> None:
        segs = [
            _seg(0.0, 5000, 0.0),
            _seg(-1.0, 400, 5.0),
        ]
        arrows = ptr.segment_into_arrows(segs, max_arrow_s=25.0)
        self.assertEqual(len(arrows), 1)
        self.assertEqual(arrows[0][-1]["rx"], -1.0)
        self.assertEqual(arrows[0][-1]["ms"], 400)


class TestSegmentsFormat(unittest.TestCase):
    def test_seg_to_semantic_straight_forward(self) -> None:
        self.assertEqual(ptr.seg_to_semantic(_seg(0.0, 2000)), {"walk_ms": 2000})

    def test_seg_to_semantic_straight_backward(self) -> None:
        self.assertEqual(ptr.seg_to_semantic(_seg(0.0, 600, ly=-1.0)), {"back_ms": 600})

    def test_seg_to_semantic_walking_turns(self) -> None:
        self.assertEqual(
            ptr.seg_to_semantic(_seg(1.0, 500, ly=1.0)),
            {"turn_deg": 44.0, "walk": True},
        )
        self.assertEqual(
            ptr.seg_to_semantic(_seg(-1.0, 250, ly=1.0)),
            {"turn_deg": -22.0, "walk": True},
        )

    def test_seg_to_semantic_standing_turn(self) -> None:
        self.assertEqual(
            ptr.seg_to_semantic(_seg(1.0, 500, ly=0.0)),
            {"turn_deg": 44.0},
        )

    def test_build_route_document_default_timed_sticks(self) -> None:
        arrows = [[_seg(0.0, 3000), _seg(1.0, 500)]]
        doc = ptr.build_route_document(arrows, [[]])
        ev_args = doc["arrows"][0]["events"][0]["args"]
        self.assertIn("timed_sticks", ev_args)
        self.assertNotIn("segments", ev_args)

    def test_build_route_document_segments_format(self) -> None:
        arrows = [[_seg(0.0, 3000), _seg(1.0, 500)]]
        doc = ptr.build_route_document(arrows, [[]], walk_format="segments")
        ev_args = doc["arrows"][0]["events"][0]["args"]
        self.assertIn("segments", ev_args)
        self.assertNotIn("timed_sticks", ev_args)
        self.assertEqual(
            ev_args["segments"],
            [{"walk_ms": 3000}, {"turn_deg": 44.0, "walk": True}],
        )

    def test_build_route_document_rejects_unknown_format(self) -> None:
        with self.assertRaises(ValueError):
            ptr.build_route_document([[_seg(0.0, 1000)]], [[]], walk_format="invalid")

    def test_cli_format_segments_end_to_end(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            plane_path = tmp_path / "test.plane.json"
            vo_path = tmp_path / "test.vo.json"
            out_path = tmp_path / "out.route.json"

            plane_path.write_text(json.dumps({"id": "test-seg", "waypoints": [], "hazards": []}), encoding="utf-8")
            # Simple L-shaped trajectory: walk north 5s, turn right 90 deg, walk east 5s
            traj = [
                {"t_s": 0.0, "x": 0.0, "y": 0.0, "yaw_deg": 0.0},
                {"t_s": 5.0, "x": 0.0, "y": 5.0, "yaw_deg": 0.0},
                {"t_s": 10.0, "x": 5.0, "y": 5.0, "yaw_deg": 90.0},
            ]
            vo_path.write_text(json.dumps({"trajectory": traj}), encoding="utf-8")

            rc = ptr.main([
                "--vo-json", str(vo_path),
                "--plane", str(plane_path),
                "--out-route", str(out_path),
                "--format", "segments",
                "--json",
            ])
            self.assertEqual(rc, 0)
            route = json.loads(out_path.read_text(encoding="utf-8"))
            ev_args = route["arrows"][0]["events"][0]["args"]
            self.assertIn("segments", ev_args)
            self.assertNotIn("timed_sticks", ev_args)
            self.assertTrue(any("turn_deg" in s for s in ev_args["segments"]))
            self.assertTrue(any("walk_ms" in s for s in ev_args["segments"]))


if __name__ == "__main__":
    unittest.main()
