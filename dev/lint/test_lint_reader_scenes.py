"""Unit tests for dev/lint/lint_reader_scenes.py."""

import json
import pathlib
import tempfile
import unittest

from dev.lint import lint_reader_scenes


class TestLintReaderScenes(unittest.TestCase):
    def _write_bytes(self, root: pathlib.Path, rel: str, data: bytes) -> pathlib.Path:
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        return path

    def _write_jsonl(
        self, root: pathlib.Path, rel: str, entries: list[dict]
    ) -> pathlib.Path:
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        text = "\n".join(json.dumps(e) for e in entries) + "\n"
        path.write_text(text, encoding="utf-8")
        return path

    def _make_valid_game(self, root: pathlib.Path, game: str = "sv") -> pathlib.Path:
        base = f"src/games/pokemon/{game}/readers/test"
        self._write_bytes(root, f"{base}/scenes/meadow/alert.jpg", b"frame-1")
        self._write_bytes(root, f"{base}/scenes/meadow/calm.png", b"frame-2")
        self._write_bytes(root, f"{base}/scenes/battle_hud/hp.jpeg", b"frame-3")
        self._write_jsonl(
            root,
            f"{base}/fixtures/scenes.probes.jsonl",
            [
                {"image": "meadow/alert.jpg", "probes": {}},
                {"image": "meadow/calm.png", "probes": {}},
                {"image": "battle_hud/hp.jpeg", "probes": {}},
            ],
        )
        self._write_jsonl(
            root,
            f"{base}/fixtures/meadow.shifted.probes.jsonl",
            [
                {"image": "bminus12/alert.jpg", "probes": {}},
                {"image": "bplus12/calm.png", "probes": {}},
            ],
        )
        return root / base

    def test_valid_scenes_layout_passes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            self.assertEqual(
                lint_reader_scenes.check_reader_test_dir(root, test_dir), []
            )

    def test_legacy_images_and_non_image_dirs_pass(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            base = "src/games/pokemon/bdsp/readers/test"
            self._write_bytes(root, f"{base}/images/battle/frame.png", b"img")
            self._write_bytes(root, f"{base}/eye_frames/chamber.pgm", b"pgm")
            self._write_jsonl(
                root,
                f"{base}/fixtures/battle.shifted.probes.jsonl",
                [{"image": "bminus12/frame.png", "probes": {}}],
            )
            self.assertEqual(
                lint_reader_scenes.check_reader_test_dir(root, root / base), []
            )

    def test_rejects_stray_image_in_readers_test_root(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            self._write_bytes(root, "src/games/pokemon/sv/readers/test/stray.jpg", b"x")
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 1)
            self.assertIn("stray image file", findings[0])

    def test_rejects_unknown_top_level_image_dir(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            self._write_bytes(
                root, "src/games/pokemon/sv/readers/test/captures/foo.png", b"x"
            )
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 1)
            self.assertIn("outside scenes/ or images/", findings[0])

    def test_rejects_file_directly_in_scenes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            self._write_bytes(
                root, "src/games/pokemon/sv/readers/test/scenes/loose.jpg", b"x"
            )
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 1)
            self.assertIn("file directly in scenes/", findings[0])

    def test_rejects_invalid_theme_name(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            self._write_bytes(
                root, "src/games/pokemon/sv/readers/test/scenes/BadTheme/a.jpg", b"z"
            )
            self._write_jsonl(
                root,
                "src/games/pokemon/sv/readers/test/fixtures/scenes.probes.jsonl",
                [
                    {"image": "meadow/alert.jpg", "probes": {}},
                    {"image": "meadow/calm.png", "probes": {}},
                    {"image": "battle_hud/hp.jpeg", "probes": {}},
                    {"image": "BadTheme/a.jpg", "probes": {}},
                ],
            )
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 1)
            self.assertIn("invalid theme name 'BadTheme'", findings[0])

    def test_rejects_nested_dir_and_unsupported_ext_in_theme(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            self._write_bytes(
                root,
                "src/games/pokemon/sv/readers/test/scenes/meadow/sub/a.jpg",
                b"nested",
            )
            self._write_bytes(
                root,
                "src/games/pokemon/sv/readers/test/scenes/meadow/notes.txt",
                b"text",
            )
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 2)
            self.assertTrue(any("nested directory" in f for f in findings))
            self.assertTrue(any("unsupported file" in f for f in findings))

    def test_rejects_empty_theme_dir(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            (test_dir / "scenes" / "empty_theme").mkdir()
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 1)
            self.assertIn("empty theme directory", findings[0])

    def test_rejects_duplicate_sha1_across_themes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            self._write_bytes(
                root,
                "src/games/pokemon/sv/readers/test/scenes/battle_hud/dup.jpg",
                b"frame-1",
            )
            self._write_jsonl(
                root,
                "src/games/pokemon/sv/readers/test/fixtures/scenes.probes.jsonl",
                [
                    {"image": "meadow/alert.jpg", "probes": {}},
                    {"image": "meadow/calm.png", "probes": {}},
                    {"image": "battle_hud/hp.jpeg", "probes": {}},
                    {"image": "battle_hud/dup.jpg", "probes": {}},
                ],
            )
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 1)
            self.assertIn("duplicate scene image", findings[0])

    def test_rejects_missing_scenes_fixture(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            (test_dir / "fixtures" / "scenes.probes.jsonl").unlink()
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 1)
            self.assertIn("missing fixture", findings[0])

    def test_rejects_missing_and_stale_fixture_entries(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            self._write_jsonl(
                root,
                "src/games/pokemon/sv/readers/test/fixtures/scenes.probes.jsonl",
                [
                    {"image": "meadow/alert.jpg", "probes": {}},
                    {"image": "meadow/deleted.jpg", "probes": {}},
                    {"image": "battle_hud/hp.jpeg", "probes": {}},
                ],
            )
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 2)
            self.assertTrue(any("missing scene frame meadow/calm.png" in f for f in findings))
            self.assertTrue(any("stale entry meadow/deleted.jpg" in f for f in findings))

    def test_rejects_orphan_shifted_fixture_without_legacy_images(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            self._write_jsonl(
                root,
                "src/games/pokemon/sv/readers/test/fixtures/ghost.shifted.probes.jsonl",
                [{"image": "bminus12/x.jpg", "probes": {}}],
            )
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 1)
            self.assertIn("no matching scenes/ghost/ directory", findings[0])

    def test_rejects_stale_frame_in_scene_shifted_fixture(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            test_dir = self._make_valid_game(root)
            self._write_jsonl(
                root,
                "src/games/pokemon/sv/readers/test/fixtures/meadow.shifted.probes.jsonl",
                [
                    {"image": "bminus12/alert.jpg", "probes": {}},
                    {"image": "bminus12/gone.jpg", "probes": {}},
                ],
            )
            findings = lint_reader_scenes.check_reader_test_dir(root, test_dir)
            self.assertEqual(len(findings), 1)
            self.assertIn("stale shifted entry", findings[0])

    def test_main_discovers_all_games_and_skips_build(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            self._make_valid_game(root, "sv")
            self._write_bytes(
                root,
                "src/games/_build/default/readers/test/stray.jpg",
                b"ignored",
            )
            self.assertEqual(lint_reader_scenes.main(["--root", str(root)]), 0)


if __name__ == "__main__":
    unittest.main()
