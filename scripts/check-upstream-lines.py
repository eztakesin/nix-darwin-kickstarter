#!/usr/bin/env python3
"""Provenance and privacy gate for the public tree.

Two independent checks over every tracked (and untracked but not ignored) text file.

1. Provenance
   Every line is compared with the repository's first commit, the state in which it was started
   from a public MIT template. Lines are NORMALISED before comparing: adjacent string literals
   joined with `+` are merged, quotes around attribute names that need none are dropped, and
   whitespace is collapsed. A line therefore cannot pass by being split or quoted differently.

   A line that still matches must appear in SETTING_LINES below. That table is the complete,
   reviewable list of what the current tree has in common with the first commit: single settings
   whose spelling is fixed by an option name and its value. Anything else fails the check.

2. Privacy
   No e-mail address outside placeholder domains, no /Users/<name> path, no age recipient, no
   40-hex OpenPGP fingerprint, no machine-specific SSH host block, no Intel-Mac reference, and
   none of a short list of legacy identifiers. Those identifiers are stored as SHA-256 digests,
   so this file does not contain them either.

Usage:
  python3 scripts/check-upstream-lines.py           # gate: exit 1 on any finding
  python3 scripts/check-upstream-lines.py --list    # print every normalised match with the first
                                                    # commit, allowed or not (to review the table)
"""

from __future__ import annotations

import hashlib
import pathlib
import re
import subprocess
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
FIRST_COMMIT = "3cf66aa11046448ebb9279f02c9d614ca9cc10ec"
MIN_LEN = 20

# Not compared for provenance: the licence texts themselves, generated lock data, and the two
# machine-local files that are never published.
PROVENANCE_EXEMPT = {
    "LICENSE",
    "THIRD-PARTY-NOTICES.md",
    "macbook/flake.lock",
    "macbook/home/trading.nix",
    "macbook/home/git-local.inc",
    "scripts/check-upstream-lines.py",
}
NEVER_SCANNED = {
    "macbook/home/trading.nix",
    "macbook/home/git-local.inc",
    "macbook/my/private.nix",
}
PRIVACY_EXEMPT = {"LICENSE", "THIRD-PARTY-NOTICES.md"}
BINARY_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp", ".icns", ".lock", ".json", ".pyc"}

# Normalised lines the current tree shares with the first commit.
#
#   "template": the line is also in the public template the repository started from
#               (ryan4yin/nix-darwin-kickstarter at 2bc5c7a, 2025-08-13; compared 2026-12-30).
#               Its MIT notice is reproduced in THIRD-PARTY-NOTICES.md.
#   "first":    the line is in this repository's first commit but not in that template: it was
#               already the owner's own setting when the repository was created.
#
# Every entry is one option assignment. The left side is a name defined by Nix, nix-darwin,
# home-manager, macOS, git, starship, yazi or eza; the right side is a literal value. There is no
# second way to write any of them, which is why they are listed instead of being disguised.
SETTING_LINES = {
    # Nix daemon and garbage-collector settings.
    'auto-optimise-store = false;': "template",
    'builders-use-substitutes = true;': "template",
    'options = lib.mkDefault "--delete-older-than 7d";': "template",
    # macOS defaults and nix-darwin options.
    'allowApplePersonalizedAdvertising = false;': "template",
    'NSNavPanelExpandedStateForSaveMode2 = true;': "template",
    'AppleSpacesSwitchOnActivate = true;': "template",
    'WebKitDeveloperExtras = true;': "template",
    'swapLeftCommandAndLeftAlt = false;': "template",
    'home = "/Users/${username}";': "template",
    'security.pam.services.sudo_local.touchIdAuth = true;': "template",
    # home-manager program options.
    'defaultEditor = true;': "template",
    'sort_dir_first = true;': "template",
    # git aliases: the alias body is a git command line.
    'dc = "diff --cached";': "template",
    'update = "submodule update --init --recursive";': "template",
    'foreach = "submodule foreach";': "template",
    'ca = "commit --amend -m";': "first",
    # Prompt, file manager and listing settings carried over from the first commit.
    'security_context = {': "first",
    'add_newline = false;': "first",
    'command_timeout = 1000;': "first",
    'success_symbol = "[>](white)";': "first",
    'error_symbol = "[>](red)";': "first",
    'format = "[$duration]($style)";': "first",
    'truncation_length = 5;': "first",
    'format = "[$path]($style) ";': "first",
    'format = "[$branch]($style) ";': "first",
    'format = "[$hash]($style) ";': "first",
    'only_detached = false;': "first",
    'tag_disabled = true;': "first",
    'format = "([$state( $progress_current/$progress_total)]($style)) ";': "first",
    'style = "bright-black";': "first",
    'format = "[$symbol$state( ($name))]($style) ";': "first",
    'format = "$time($style) ";': "first",
    'style = "bold yellow";': "first",
    'utc_time_offset = "-5";': "first",
    'border_symbol = "│";': "first",
    'syntect_theme = "~/.config/bat/themes/Catppuccin-latte.tmTheme";': "first",
}

# Lowercase SHA-256 digests of legacy identifiers that must not come back.
FORBIDDEN_TOKEN_SHA256 = {
    "eb1976654ff2b8ee46f218c980172b82a4e8cf862c3bfba2b86d415284c0a376": "legacy_personal_token",
    "1d4a9ff4a2ba2a4e40eb33da60a737eb26311f9538411f235f8c70df70e98874": "legacy_personal_token",
    "a83f0b84cc9bc70709b6c7a560103fc43f3cf07d70ca1f7a3877b7ff8d5b34f9": "legacy_personal_email",
    "5611aa862c8eb12b513483be9b72c187d4edab036e82339792bfab3b590bf583": "upstream_handle",
    "1b963d93fb2b755679129f950f53c88565d918b34721cc711867477a860f42d4": "personal_handle",
}
TOKEN_RE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}|[A-Za-z0-9_-]{4,}")

ALLOWED_EMAIL_DOMAINS = (
    "@example.com",
    "@example.org",
    "@example.net",
    "@example.invalid",
    "@ssf.network",
    "@users.noreply.github.com",
)
STRUCTURAL_PATTERNS = [
    ("non_placeholder_email", re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b")),
    ("hardcoded_user_home", re.compile(r"/Users/(?!operator\b|example\b)[A-Za-z0-9._-]+")),
    ("age_recipient", re.compile(r"\bage1(?:yubikey1|tag1|[a-z0-9])[a-z0-9]{20,}\b")),
    ("gpg_fingerprint_40hex", re.compile(r"\b[0-9A-F]{40}\b")),
    ("intel_mac", re.compile(r"x86_64-darwin|\bIntel\s+Mac\b", re.IGNORECASE)),
]

# In the public ssh module only the catch-all block and the public forge may be named; a machine's
# own hosts go to the git-ignored my/private.nix (ssh.hosts).
SSH_MODULE = "macbook/home/ssh.nix"
PUBLIC_SSH_HOSTS = {"*", "github.com"}
SSH_BLOCK_RE = re.compile(r'^\s*"?([A-Za-z0-9*._-]+)"?\s*=\s*\{\s*$')
SSH_DIRECTIVE_RE = re.compile(r"^\s*(User|IdentityFile|HostName|Hostname|ProxyJump)\s*=")

_JOIN_RE = re.compile(r'"([^"\\]*)"\s*\+\s*"([^"\\]*)"')
_WRAP_RE = re.compile(r'^\(("(?:[^"\\]|\\.)*")\)([;,]?)$')
_QUOTED_ATTR_RE = re.compile(r'(^|\.)"([A-Za-z_][A-Za-z0-9_\'-]*)"(\s*=|\.)')


def normalise(line: str) -> str:
    """Undo spelling differences that do not change what a line says."""
    s = line.strip()
    previous = None
    while previous != s:
        previous = s
        s = _JOIN_RE.sub(lambda m: '"' + m.group(1) + m.group(2) + '"', s)
    s = _WRAP_RE.sub(r"\1\2", s)
    previous = None
    while previous != s:
        previous = s
        s = _QUOTED_ATTR_RE.sub(r"\1\2\3", s)
    return re.sub(r"\s+", " ", s)


def git(*args: str) -> str:
    return subprocess.check_output(["git", "-C", str(REPO), *args], text=True, errors="ignore")


def first_commit_lines() -> set[str]:
    lines: set[str] = set()
    for rel in git("ls-tree", "-r", "--name-only", FIRST_COMMIT).splitlines():
        if rel.endswith(".lock") or rel == "LICENSE":
            continue
        for raw in git("show", f"{FIRST_COMMIT}:{rel}").splitlines():
            s = normalise(raw)
            if len(s) >= MIN_LEN:
                lines.add(s)
    return lines


def scan_privacy(rel: str, lineno: int, line: str) -> list[str]:
    hits: list[str] = []
    for token in TOKEN_RE.findall(line):
        label = FORBIDDEN_TOKEN_SHA256.get(hashlib.sha256(token.lower().encode()).hexdigest())
        if label:
            hits.append(f"{rel}:{lineno}: [{label}] {line.strip()}")
    if rel == "scripts/check-upstream-lines.py":
        return hits  # the patterns below describe themselves in this file
    for label, pattern in STRUCTURAL_PATTERNS:
        for match in pattern.finditer(line):
            if label == "non_placeholder_email" and match.group(0).lower().endswith(ALLOWED_EMAIL_DOMAINS):
                continue
            hits.append(f"{rel}:{lineno}: [{label}] {line.strip()}")
    return hits


def scan_ssh_hosts(text: str) -> list[str]:
    """Host blocks in the public ssh module other than the public ones."""
    hits: list[str] = []
    lines = text.splitlines()
    start = next((i for i, l in enumerate(lines) if re.match(r"^\s*settings\s*=", l)), None)
    if start is None:
        return hits
    for index, line in enumerate(lines):
        if index <= start:
            continue
        match = SSH_BLOCK_RE.match(line)
        if not match or match.group(1) in PUBLIC_SSH_HOSTS:
            continue
        indent = len(line) - len(line.lstrip())
        for follow in lines[index + 1 :]:
            if follow.strip() and len(follow) - len(follow.lstrip()) <= indent:
                break
            if SSH_DIRECTIVE_RE.match(follow):
                hits.append(f"{SSH_MODULE}:{index + 1}: [private_ssh_host] {line.strip()}")
                break
    return hits


def main() -> int:
    list_mode = "--list" in sys.argv[1:]
    baseline = first_commit_lines()
    candidates = sorted(
        set(git("ls-files").splitlines())
        | set(git("ls-files", "--others", "--exclude-standard").splitlines())
    )

    shared: list[str] = []
    allowed: list[str] = []
    privacy: list[str] = []
    seen_allowed: set[str] = set()

    for rel in candidates:
        path = REPO / rel
        if not path.is_file() or path.suffix.lower() in BINARY_SUFFIXES or rel in NEVER_SCANNED:
            continue
        text = path.read_text(encoding="utf-8", errors="ignore")
        for lineno, line in enumerate(text.splitlines(), 1):
            if rel not in PROVENANCE_EXEMPT:
                s = normalise(line)
                if len(s) >= MIN_LEN and s in baseline:
                    if s in SETTING_LINES:
                        seen_allowed.add(s)
                        allowed.append(f"{rel}:{lineno}: [{SETTING_LINES[s]}] {s}")
                    else:
                        shared.append(f"{rel}:{lineno}: {s}")
            if rel not in PRIVACY_EXEMPT:
                privacy.extend(scan_privacy(rel, lineno, line))
        if rel == SSH_MODULE:
            privacy.extend(scan_ssh_hosts(text))

    if list_mode:
        for entry in allowed:
            print("allowed  " + entry)
        for entry in shared:
            print("NOT LISTED  " + entry)
        return 0

    stale = sorted(set(SETTING_LINES) - seen_allowed)
    failed = False
    if shared:
        failed = True
        print(f"FAIL: {len(shared)} line(s) equal to the first commit and not in SETTING_LINES:", file=sys.stderr)
        for entry in shared[:40]:
            print("  " + entry, file=sys.stderr)
    if stale:
        failed = True
        print(f"FAIL: {len(stale)} SETTING_LINES entr(y/ies) no longer match anything; remove them:", file=sys.stderr)
        for entry in stale:
            print("  " + entry, file=sys.stderr)
    if privacy:
        failed = True
        print(f"FAIL: {len(privacy)} privacy finding(s):", file=sys.stderr)
        for entry in privacy[:40]:
            print("  " + entry, file=sys.stderr)
    if failed:
        return 1

    template = sum(1 for s in seen_allowed if SETTING_LINES[s] == "template")
    print(
        f"OK: {len(candidates)} files checked. Lines equal to the first commit after normalisation: "
        f"{len(seen_allowed)} distinct, all listed in SETTING_LINES "
        f"({template} also in the public template, {len(seen_allowed) - template} only in the first commit). "
        "Privacy findings: 0."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
