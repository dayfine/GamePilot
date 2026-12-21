"""Tests of plane_svg: a plane's checks, its legs and its drawing."""

import json
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import plane_svg  # noqa: E402


def plane():
    return {
        "format": plane_svg.FORMAT,
        "id": "two-legs",
        "unit": "seconds of running on foot",
        "origin": "a door, facing out",
        "source": "made up for the test",
        "landmarks": [{"id": "tree", "x": 4.0, "y": 12.0, "error": 1.0, "note": "a tree"}],
        "hazards": [{"id": "rim", "kind": "drop", "points": [[-6.0, 0.0], [-6.0, 8.0]], "note": "a drop"}],
        "waypoints": [
            {"id": "door", "x": 0.0, "y": 0.0, "marks": "the door", "drive_s": 0.0},
            {"id": "corner", "x": 0.0, "y": 10.0, "marks": "the tree on the right", "drive_s": 10.0},
            {"id": "end", "x": -10.0, "y": 10.0, "marks": "the huts ahead", "drive_s": 20.0},
        ],
        "routes": [{"id": "door-to-end", "waypoints": ["door", "corner", "end"]}],
        "driven": [[0.0, 0.0], [0.5, 5.0], [0.0, 10.0], [-10.0, 10.0]],
    }


class PlaneSvgTest(unittest.TestCase):
    def test_a_valid_plane_has_no_problems(self):
        self.assertEqual(plane_svg.problems(plane()), [])

    def test_problems_name_what_is_wrong(self):
        bad = plane()
        bad["routes"][0]["waypoints"].append("nowhere")
        bad["hazards"][0]["kind"] = "lava"
        bad["landmarks"][0]["id"] = "door"
        text = " ".join(plane_svg.problems(bad))
        self.assertIn("nowhere", text)
        self.assertIn("kind must be one of", text)
        self.assertIn('"door" is used twice', text)

    def test_a_hazard_on_the_driven_path_is_a_problem(self):
        bad = plane()
        x, y = bad["driven"][1]
        bad["hazards"].append(
            {
                "id": "rock-on-the-path",
                "kind": "rock",
                "points": [[x - 1, y - 1], [x + 1, y - 1], [x + 1, y + 1], [x - 1, y + 1], [x - 1, y - 1]],
                "note": "",
            }
        )
        self.assertIn('the driven path goes through hazard "rock-on-the-path"', plane_svg.problems(bad))

    def test_keys_are_fixed_and_ordered(self):
        bad = plane()
        bad["extra"] = 1
        self.assertIn("keys must be exactly", plane_svg.problems(bad)[0])

    def test_legs_follow_from_the_waypoints(self):
        first, second = plane_svg.legs(plane(), plane()["routes"][0])
        self.assertEqual(first[:2], ("door", "corner"))
        self.assertAlmostEqual(first[2], 0.0)
        self.assertAlmostEqual(first[3], 0.0)
        self.assertAlmostEqual(first[4], 10.0)
        self.assertAlmostEqual(second[2], -90.0)
        self.assertAlmostEqual(second[3], -90.0)
        self.assertAlmostEqual(second[4], 10.0)

    def test_the_drawing_names_every_part_and_is_repeatable(self):
        text = plane_svg.svg(plane())
        self.assertEqual(text, plane_svg.svg(plane()))
        for part in ('id="tree"', 'id="rim"', 'id="corner"', 'id="door-to-end"', 'id="driven"', "10 s, turn -90"):
            self.assertIn(part, text)

    def test_check_finds_a_missing_then_a_stale_drawing(self):
        with tempfile.TemporaryDirectory() as root:
            path = pathlib.Path(root) / "two-legs.plane.json"
            path.write_text(json.dumps(plane()))
            self.assertIn("missing or stale", plane_svg.check(root)[0])
            self.assertEqual(plane_svg.main([str(path)]), 0)
            self.assertEqual(plane_svg.check(root), [])
            moved = plane()
            moved["waypoints"][2]["x"] = -12.0
            path.write_text(json.dumps(moved))
            self.assertIn("missing or stale", plane_svg.check(root)[0])


if __name__ == "__main__":
    unittest.main()
