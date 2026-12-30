#!/usr/bin/env python3
"""Checks the links into the repo of every tracked .md outside third_party/.

- The file or folder a link names exists. A link that starts with / is from the repo root, as
  GitHub reads it.
- No link climbs with ../: it is written from the root, so that it holds when the page moves.
- A link to an .ml or .mli whose whole text is one capitalised name in backticks, as in
  [`Walk_interrupt.Battle_over`](/src/games/pokemon/sv/actions/lib/walk_interrupt.mli),
  names that file's module, and each name after the module stands in the file outside comments.

So a renamed or moved module fails here until the docs that link it are changed too. A link is
[text](target), its text wrapped or not, or a [name]: target line. Links to the web, and the heading
a link ends on, are not checked.

  python3 dev/lint/lint_doc_links.py      exit 1 with one line per broken link
"""
import pathlib
import re
import subprocess
import sys

# The text may wrap, but not over a blank line, and may hold one more pair of brackets.
LINK = re.compile(r"""\[((?:[^\[\]\n]|\n(?![ \t]*\n)|\[[^\[\]]*\])*)\]"""
                  r"""\(\s*([^)\s]+)(?:\s+(?:"[^"]*"|'[^']*'))?\s*\)""")
DEFINITION = re.compile(r"^ {0,3}\[([^\[\]\n]+)\]:[ \t]*(\S+)", re.MULTILINE)
ELSEWHERE = re.compile(r"[a-z][\w+.-]*:|#|//")
CODE_NAME = re.compile(r"`([A-Z]\w*(?:\.\w+)*)`")


def without_comments(source):
    """The OCaml source with its comments, nested ones too, left out."""
    kept, depth = [], 0
    for part in re.split(r"(\(\*|\*\))", source):
        if part == "(*":
            depth += 1
        elif part == "*)":
            depth = max(0, depth - 1)
        elif depth == 0:
            kept.append(part)
    return "".join(kept)


def name_problem(name, target):
    """Why `name` is not something the OCaml file `target` holds, or None."""
    module = target.stem[0].upper() + target.stem[1:]
    parts = name.split(".")
    if module not in parts:
        return f"`{name}` is not in module {module}"
    source = without_comments(target.read_text(encoding="utf-8"))
    for part in parts[parts.index(module) + 1:]:
        if not re.search(rf"\b{re.escape(part)}\b", source):
            return f"{target.name} has no `{part}`"
    return None


def link_problem(root, doc, text, link):
    """What is wrong with one link of `doc`, a path from `root`, or None."""
    if ELSEWHERE.match(link):
        return None
    path = link.split("#")[0]
    target = root / path[1:] if path.startswith("/") else (root / doc).parent / path
    if not target.exists():
        return "no such file"
    if ".." in path.split("/"):
        if not target.resolve().is_relative_to(root.resolve()):
            return "leads outside the repo"
        from_root = target.resolve().relative_to(root.resolve()).as_posix()
        return f"write it from the repo root: /{from_root}"
    name = CODE_NAME.fullmatch(text)
    if name and target.suffix in (".ml", ".mli"):
        return name_problem(name[1], target)
    return None


def links(source):
    """Where each link's target stands in the doc, with the link's text and target."""
    for link in LINK.finditer(source):
        yield link.start(2), link[1], link[2]
        for image in LINK.finditer(source, link.start(1), link.end(1)):
            yield image.start(2), image[1], image[2]
    for link in DEFINITION.finditer(source):
        yield link.start(2), link[1], link[2]


def problems(root, docs):
    """`doc:line: link: problem` for each broken link of the docs, paths from `root`."""
    for doc in docs:
        source = (root / doc).read_text(encoding="utf-8")
        for start, text, link in sorted(links(source)):
            problem = link_problem(root, doc, text, link)
            if problem:
                yield f"{doc}:{source.count(chr(10), 0, start) + 1}: {link}: {problem}"


def main():
    root = pathlib.Path(__file__).resolve().parents[2]
    listed = subprocess.run(["git", "-C", str(root), "ls-files", "*.md"],
                            capture_output=True, text=True, check=True).stdout.splitlines()
    found = list(problems(root, [d for d in listed if not d.startswith("third_party/")]))
    print("\n".join(found) if found else "lint_doc_links: ok")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
