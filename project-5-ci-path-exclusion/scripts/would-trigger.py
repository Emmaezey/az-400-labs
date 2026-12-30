#!/usr/bin/env python3
"""Offline simulator of the Azure Pipelines CI path filter used in Project 5.

Answers: "would this commit (or range) start a build?" without touching Azure.
Rules modeled (Azure Pipelines YAML trigger.paths):
  * paths are relative to the repo root and case sensitive
  * a plain path is a prefix match: 'folder1' covers folder1/** (but not folder10/)
  * '*' and '?' wildcards are allowed
  * with no include list, everything is included
  * the push triggers if ANY changed file is included and not excluded
  * '[skip ci]' and the other skip markers in the commit message suppress the run

Usage:
  scripts/would-trigger.py HEAD               # last commit
  scripts/would-trigger.py main..feature/x    # a whole push
  scripts/would-trigger.py --files a.txt folder1/b.txt
"""
import argparse
import fnmatch
import subprocess
import sys

INCLUDE: list[str] = []          # mirrors trigger.paths.include (empty = all)
EXCLUDE = ["folder1"]            # mirrors trigger.paths.exclude
SKIP_MARKERS = ["[skip ci]", "[ci skip]", "skip-checks: true", "skip-checks:true",
                "[skip azurepipelines]", "[azurepipelines skip]",
                "[skip azpipelines]", "[azpipelines skip]", "***NO_CI***"]


def matches(path: str, pattern: str) -> bool:
    pattern = pattern.strip("/")
    if any(c in pattern for c in "*?"):
        return fnmatch.fnmatchcase(path, pattern) or fnmatch.fnmatchcase(path, pattern + "/*")
    return path == pattern or path.startswith(pattern + "/")


def file_counts(path: str) -> bool:
    included = not INCLUDE or any(matches(path, p) for p in INCLUDE)
    return included and not any(matches(path, p) for p in EXCLUDE)


def git(*args: str) -> str:
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("rev", nargs="?", default="HEAD")
    ap.add_argument("--files", nargs="+", help="check these paths instead of a git revision")
    a = ap.parse_args()

    message = ""
    if a.files:
        files = a.files
    elif ".." in a.rev:
        files = git("diff", "--name-only", a.rev).split()
        message = git("log", "-1", "--format=%B", a.rev.split("..")[1] or "HEAD")
    else:
        files = git("diff-tree", "--no-commit-id", "--name-only", "-r", "--root", a.rev).split()
        message = git("log", "-1", "--format=%B", a.rev)

    for f in files:
        print(f"  {'counts  ' if file_counts(f) else 'excluded'}  {f}")
    marker = next((m for m in SKIP_MARKERS if m.lower() in message.lower()), None)
    if marker:
        print(f"=> NO BUILD (commit message contains {marker})")
        return 1
    if any(file_counts(f) for f in files):
        print("=> BUILD TRIGGERED")
        return 0
    print("=> NO BUILD (every changed file is excluded)")
    return 1


if __name__ == "__main__":
    sys.exit(main())
