"""Unit tests for dev/lint/lint_doc_links.py."""

import contextlib
import io
import pathlib
import tempfile
import unittest
from unittest import mock

from dev.lint import lint_doc_links

INTERFACE = """(** What a walk answers; see [Gone]. (* [Nested] *) Not [Later]. *)
type t = Continue | Battle_over of { won : bool }
val answer : t -> string
"""


class TestLintDocLinks(unittest.TestCase):
    def _problems(self, line):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            (root / "docs").mkdir()
            (root / "src").mkdir()
            (root / "src/walk_interrupt.mli").write_text(INTERFACE, encoding="utf-8")
            (root / "src/plan.ml").write_text("let steps = []\n", encoding="utf-8")
            (root / "docs/a.md").write_text("# A\n\n" + line + "\n", encoding="utf-8")
            return list(lint_doc_links.problems(root, ["docs/a.md"]))

    def _code(self, name):
        return self._problems(f"[`{name}`](/src/walk_interrupt.mli)")

    def test_what_exists_passes(self):
        for link in ("/src/walk_interrupt.mli", "/src", "/docs/a.md#a", "a.md", "a.md#a", "#a",
                     "https://example.com/none", "//example.com/none", "mailto:none"):
            self.assertEqual(self._problems(f"See [it]({link})."), [], link)

    def test_a_missing_file_is_named_with_its_line(self):
        self.assertEqual(self._problems("[a](a.md) and [b](b.md)"),
                         ["docs/a.md:3: b.md: no such file"])

    def test_a_missing_file_from_the_root_is_named(self):
        self.assertEqual(self._problems("[a](/docs/gone.md)"),
                         ["docs/a.md:3: /docs/gone.md: no such file"])

    def test_a_link_that_climbs_is_told_its_path_from_the_root(self):
        self.assertEqual(self._problems("[it](../src/plan.ml#L1)"),
                         ["docs/a.md:3: ../src/plan.ml#L1: "
                          "write it from the repo root: /src/plan.ml"])

    def test_a_link_out_of_the_repo_fails(self):
        for link in ("../..", "/.."):
            self.assertEqual(self._problems(f"[it]({link})"),
                             [f"docs/a.md:3: {link}: leads outside the repo"])

    def test_every_form_of_link_is_checked(self):
        for link, line in (("[a wrapped\ntext](gone.md)", 4), ('[a](gone.md "A title")', 3),
                           ("[a]: gone.md", 3), ("[see [x]](gone.md)", 3),
                           ("[![i](a.md)](gone.md)", 3), ("[![i](gone.md)](a.md)", 3)):
            self.assertEqual(self._problems(link),
                             [f"docs/a.md:{line}: gone.md: no such file"], link)

    def test_brackets_a_blank_line_apart_are_no_link(self):
        self.assertEqual(self._problems("[a\n\nb](gone.md)"), [])

    def test_a_names_every_part_is_checked(self):
        self.assertEqual(self._code("Walk_interrupt.Battle_over.lost"),
                         ["docs/a.md:3: /src/walk_interrupt.mli: "
                          "walk_interrupt.mli has no `lost`"])

    def test_an_ml_file_is_checked_too(self):
        self.assertEqual(self._problems("[`Plan.steps`](/src/plan.ml)"), [])
        self.assertEqual(self._problems("[`Plan.stops`](/src/plan.ml)"),
                         ["docs/a.md:3: /src/plan.ml: plan.ml has no `stops`"])

    def test_names_the_file_holds_pass(self):
        for name in ("Walk_interrupt", "Walk_interrupt.Battle_over", "Walk_interrupt.answer",
                     "Sv_actions.Walk_interrupt.t", "Walk_interrupt.Battle_over.won"):
            self.assertEqual(self._code(name), [], name)

    def test_a_name_the_file_lacks_fails(self):
        for name in ("Battle", "answers", "Gone", "Nested", "Later"):
            self.assertEqual(
                self._code("Walk_interrupt." + name),
                ["docs/a.md:3: /src/walk_interrupt.mli: "
                 f"walk_interrupt.mli has no `{name}`"])

    def test_another_modules_name_fails(self):
        self.assertEqual(
            self._code("Map_walk.Battle_over"),
            ["docs/a.md:3: /src/walk_interrupt.mli: "
             "`Map_walk.Battle_over` is not in module Walk_interrupt"])

    def test_plain_text_may_link_code(self):
        self.assertEqual(self._problems("[what it answers](/src/walk_interrupt.mli)"), [])

    def _main(self, found):
        with mock.patch.object(lint_doc_links, "problems", return_value=iter(found)) as problems:
            with contextlib.redirect_stdout(io.StringIO()) as out:
                code = lint_doc_links.main()
        self.assertFalse([d for d in problems.call_args.args[1] if d.startswith("third_party/")])
        return code, out.getvalue()

    def test_a_broken_link_fails_the_run(self):
        self.assertEqual(self._main(["docs/a.md:3: b.md: no such file"]),
                         (1, "docs/a.md:3: b.md: no such file\n"))
        self.assertEqual(self._main([]), (0, "lint_doc_links: ok\n"))


if __name__ == "__main__":
    unittest.main()
