"""Unit tests for dev/lint/lint_plan_json.py."""

import json
import pathlib
import tempfile
import unittest

from dev.lint import lint_plan_json


class TestLintPlanJson(unittest.TestCase):
    def _write_plan(self, root: pathlib.Path, rel: str, data: dict) -> pathlib.Path:
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def test_accepts_lists_within_caps(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            p = self._write_plan(
                root,
                "src/a.plan.json",
                {"checkpoint": {"events": [{"steps": list(range(20))}] * 25}},
            )
            self.assertEqual(lint_plan_json.check_plans(root, [p], {}), [])

    def test_flags_overlong_non_event_list(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            p = self._write_plan(
                root,
                "src/a.plan.json",
                {"checkpoint": {"events": [{"args": {"steps": list(range(21))}}]}},
            )
            findings = lint_plan_json.check_plans(root, [p], {})
            self.assertEqual(len(findings), 1)
            self.assertIn("$.checkpoint.events[0].args.steps", findings[0])
            self.assertIn("21 items (max 20)", findings[0])

    def test_flags_overlong_events_list(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            p = self._write_plan(
                root,
                "src/a.plan.json",
                {"checkpoint": {"events": [{}] * 26}},
            )
            findings = lint_plan_json.check_plans(root, [p], {})
            self.assertEqual(len(findings), 1)
            self.assertIn("$.checkpoint.events", findings[0])
            self.assertIn("26 items (max 25)", findings[0])

    def test_route_cap_allows_up_to_40_waypoints(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            p_ok = self._write_plan(
                root,
                "src/ok.plan.json",
                {
                    "checkpoint": {
                        "events": [
                            {"args": {"route": list(range(40))}},
                            {"args": {"route": {"offsets": list(range(40))}}},
                        ]
                    }
                },
            )
            self.assertEqual(lint_plan_json.check_plans(root, [p_ok], {}), [])

            p_bad = self._write_plan(
                root,
                "src/bad.plan.json",
                {
                    "checkpoint": {
                        "events": [
                            {"args": {"route": list(range(41))}},
                            {"args": {"route": {"offsets": list(range(41))}}},
                        ]
                    }
                },
            )
            findings = lint_plan_json.check_plans(root, [p_bad], {})
            self.assertEqual(len(findings), 2)
            self.assertIn("41 items (max 40)", findings[0])
            self.assertIn("41 items (max 40)", findings[1])

    def test_lets_go_stops_cap_allows_up_to_30(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            p_ok = self._write_plan(
                root,
                "src/ok.plan.json",
                {"checkpoint": {"events": [{"args": {"lets_go_stops": list(range(30))}}]}},
            )
            self.assertEqual(lint_plan_json.check_plans(root, [p_ok], {}), [])

            p_bad = self._write_plan(
                root,
                "src/bad.plan.json",
                {"checkpoint": {"events": [{"args": {"lets_go_stops": list(range(31))}}]}},
            )
            findings = lint_plan_json.check_plans(root, [p_bad], {})
            self.assertEqual(len(findings), 1)
            self.assertIn("31 items (max 30)", findings[0])

    def test_waiver_ratchet_and_stale_detection(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            p = self._write_plan(
                root,
                "src/a.plan.json",
                {"checkpoint": {"events": [{"steps": list(range(23))}]}},
            )
            waivers = {("src/a.plan.json", "$.checkpoint.events[0].steps"): 23}
            self.assertEqual(lint_plan_json.check_plans(root, [p], waivers), [])

            # Exceeding waived limit fails.
            waivers_tight = {("src/a.plan.json", "$.checkpoint.events[0].steps"): 22}
            findings = lint_plan_json.check_plans(root, [p], waivers_tight)
            self.assertEqual(len(findings), 1)
            self.assertIn("exceeds waived limit 22", findings[0])

            # Stale waiver fails.
            waivers_stale = {
                ("src/a.plan.json", "$.checkpoint.events[0].steps"): 23,
                ("src/b.plan.json", "$.checkpoint.events"): 30,
            }
            findings_stale = lint_plan_json.check_plans(root, [p], waivers_stale)
            self.assertEqual(len(findings_stale), 1)
            self.assertIn("stale waiver", findings_stale[0])


if __name__ == "__main__":
    unittest.main()
