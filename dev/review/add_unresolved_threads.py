#!/usr/bin/env python3
"""Adds `"unresolvedThreads": N` to a PR's `gh pr view` JSON: how many of its review threads (line
comments) are not resolved. dev/review/gate_row.py holds a PR with any open thread at
"answer comments (N)" (user, 2026-12-20: "do you also check PRs for comment as part of the
process?"). A thread is answered by a reply and the fix pushed, then resolved
(.agents/rules/operating-rules.md, "Answer every review comment before a merge"). When the
threads cannot be read, N is -1 and the gate holds the PR as "answer comments (unread)".

Usage:
  python3 -I dev/review/add_unresolved_threads.py <owner/repo> <pr> <view.json>
"""
import json
import subprocess
import sys

QUERY = """query($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) { reviewThreads(first: 100) { nodes { isResolved } } }
  }
}"""
UNREAD = -1


def unresolved(repo, number):
    owner, name = repo.split("/", 1)
    done = subprocess.run(
        ["gh", "api", "graphql", "-f", "query=" + QUERY, "-F", "owner=" + owner,
         "-F", "name=" + name, "-F", "number=" + str(number),
         "--jq", "[.data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved | not)] | length"],
        capture_output=True, text=True, check=False)
    if done.returncode != 0:
        return UNREAD
    try:
        return int(done.stdout.strip())
    except ValueError:
        return UNREAD


def main():
    repo, number, path = sys.argv[1], sys.argv[2], sys.argv[3]
    with open(path) as f:
        view = json.load(f)
    view["unresolvedThreads"] = unresolved(repo, number)
    with open(path, "w") as f:
        json.dump(view, f)


if __name__ == "__main__":
    main()
