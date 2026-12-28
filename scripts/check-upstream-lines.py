#!/usr/bin/env python3
"""Gate check for nix-darwin-kickstarter clean single-attribution state.

Verifies two properties across all tracked non-exempt files on HEAD:
  1. Zero shared non-trivial lines (>=20 chars) against the historical initial commit (3cf66aa).
  2. Zero personal identifiers, emails, usernames, YubiKey recipients, or x86_64/Intel Mac references.
"""

from __future__ import annotations

import pathlib
import re
import subprocess
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
UPSTREAM_INIT = "3cf66aa11046448ebb9279f02c9d614ca9cc10ec"

EXEMPT_UPSTREAM_CHECK = {
    "LICENSE",
    "THIRD-PARTY-NOTICES.md",
    "macbook/flake.lock",
    "macbook/home/trading.nix",
    "macbook/home/git-local.inc",
}

BINARY_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp", ".icns", ".lock", ".json", ".pyc"}

PII_PATTERNS = [
    ("personal_name", re.compile(r"amatoki|shiohara", re.IGNORECASE)),
    ("upstream_author", re.compile(r"ryan4yin|Ryan\s+Yin", re.IGNORECASE)),
    ("personal_email", re.compile(r"qwquq@proton\.me", re.IGNORECASE)),
    ("personal_handle", re.compile(r"\beztakesin\b")),
    ("hardcoded_user_home", re.compile(r"/Users/macbook")),
    ("yubikey_recipient", re.compile(r"age1yubikey1qgme5|age1tag1qv0r|age15gty9f")),
    ("intel_mac", re.compile(r"x86_64-darwin|\bIntel\s+Mac\b", re.IGNORECASE)),
]


def upstream_line_set() -> set[str]:
    files = subprocess.check_output(
        ["git", "-C", str(REPO), "ls-tree", "-r", "--name-only", UPSTREAM_INIT],
        text=True,
    ).splitlines()
    lines: set[str] = set()
    for rel in files:
        if rel.endswith((".lock",)) or rel in {"LICENSE"}:
            continue
        blob = subprocess.check_output(
            ["git", "-C", str(REPO), "show", f"{UPSTREAM_INIT}:{rel}"],
            text=True,
            errors="ignore",
        )
        for raw in blob.splitlines():
            s = raw.strip()
            if len(s) >= 20 and not s.startswith(("#", "{", "}")):
                lines.add(s)
    return lines


def main() -> int:
    init_lines = upstream_line_set()
    tracked = subprocess.check_output(
        ["git", "-C", str(REPO), "ls-files"],
        text=True,
    ).splitlines()
    others = subprocess.check_output(
        ["git", "-C", str(REPO), "ls-files", "--others", "--exclude-standard"],
        text=True,
    ).splitlines()

    candidates = sorted(set(tracked) | set(others))
    shared_hits: list[str] = []
    pii_hits: list[str] = []

    for rel in candidates:
        path = REPO / rel
        if not path.is_file() or path.suffix.lower() in BINARY_SUFFIXES:
            continue
        if rel in {"macbook/home/trading.nix", "macbook/home/git-local.inc", "macbook/my/private.nix"}:
            continue
        text = path.read_text(encoding="utf-8", errors="ignore")

        if rel not in EXEMPT_UPSTREAM_CHECK and rel != "scripts/check-upstream-lines.py":
            for lineno, line in enumerate(text.splitlines(), 1):
                s = line.strip()
                if s in init_lines:
                    shared_hits.append(f"{rel}:{lineno}: {s}")

        if rel not in {"LICENSE", "THIRD-PARTY-NOTICES.md", "scripts/check-upstream-lines.py"}:
            for label, pat in PII_PATTERNS:
                for lineno, line in enumerate(text.splitlines(), 1):
                    if pat.search(line):
                        pii_hits.append(f"{rel}:{lineno}: [{label}] {line.strip()}")

    if shared_hits:
        print(f"FAIL: {len(shared_hits)} line(s) shared with upstream {UPSTREAM_INIT}:", file=sys.stderr)
        for h in shared_hits[:40]:
            print("  " + h, file=sys.stderr)
    if pii_hits:
        print(f"FAIL: {len(pii_hits)} PII / Intel / attribution violation(s):", file=sys.stderr)
        for h in pii_hits[:40]:
            print("  " + h, file=sys.stderr)

    if shared_hits or pii_hits:
        return 1

    print(f"OK: checked {len(candidates)} candidate files — 0 upstream shared lines, 0 PII/Intel hits.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
