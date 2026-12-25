#!/usr/bin/env python3
# shared/history/make-vectors.py (envsurance)
"""Writes the shared test vectors of stashed copies and of a file's history, from the reference implementation.

A restore can stash the files it replaces: a plain copy of each, named by stash_name, until the user has checked
the restore. A file's history is every version of it the backups hold, shown two at a time with the lines that
changed marked, and with every value hidden until the user asks to see it. Every version of Envsurance names,
marks and hides the same way: the Mac app's EnvsuranceCore in Swift and apps/cli in Python run these cases.

    python3 shared/history/make-vectors.py            writes vectors.json next to this script
    python3 shared/history/make-vectors.py --check    fails when the committed file is not what this writes

Python 3.9 or later, standard library only. Run it from anywhere. Writes one file in the repo.
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
OUT = HERE / "vectors.json"

STASH_SUFFIX = ".stashed"
HIDDEN = "\u2022" * 6
# The longest a name before = or : may be. Anything longer is text, not a name.
LONGEST_NAME = 100
# A word of a comment this long or longer is taken for a key.
SECRET_WORD = 16
# The most pairs of lines compared one by one. A file with more has its lines matched by what they say alone.
MOST_PAIRS = 4_000_000


# MARK: Stashed copies


def stash_name(name, number):
    """The name of a stashed copy: the file's own name and .stashed, then a number when that name is taken."""
    return name + STASH_SUFFIX if number == 1 else "%s%s-%d" % (name, STASH_SUFFIX, number)


def stashed_from(name):
    """The name of the file that a copy with this name was made of, or None when it is no copy's name."""
    found = re.fullmatch(r"(.+)\.stashed(-[0-9]+)?", name, re.DOTALL)
    return found.group(1) if found else None


# MARK: Hiding values


def is_name(text):
    """Whether text can be the name before a value: short, with a letter or digit, and nothing a value would hold."""
    return (len(text) <= LONGEST_NAME and any(c.isascii() and c.isalnum() for c in text)
            and all(c.isascii() and (c.isalnum() or c in "_-.$/@[]\"' \t") for c in text))


def is_padded(text):
    """Whether text is a key written in base64 or base32, whose padding would otherwise read as an empty value: = signs
    alone after the first one, or one = after 16 characters or more in both upper and lower case."""
    body = text.rstrip("=")
    if not body or not all(c.isascii() and (c.isalnum() or c in "+/_-") for c in body):
        return False
    signs = len(text) - len(body)
    mixed = any(c.isupper() for c in body) and any(c.islower() for c in body)
    return signs > 1 or (signs == 1 and len(body) >= SECRET_WORD and mixed)


def hidden_value(value):
    """What is shown for the text after a name: nothing to hide in an empty value or in what only opens a block."""
    bare = value.strip(" \t")
    if bare in ("", "{", "[", "|", ">", "|-", ">-", "{}", "[]", "{},", "[],"):
        return value
    lead = value[:len(value) - len(value.lstrip(" \t"))]
    return lead + HIDDEN + ("," if bare.endswith(",") else "")


def hidden(line):
    """A line of a file with its value hidden, and everything that says what the line is about left to read."""
    bare = line.strip(" \t")
    if not bare or all(c in "{}[](),;" for c in bare):
        return line
    if re.fullmatch(r"-----(BEGIN|END) [A-Z0-9 ]+-----", bare):
        return line
    lead = line[:len(line) - len(line.lstrip(" \t"))]
    tag = re.fullmatch(r"<([A-Za-z]+)>(.*)</([A-Za-z]+)>", bare, re.DOTALL)
    if tag:
        if tag.group(1) == "key" or not tag.group(2):
            return line
        return "%s<%s>%s</%s>" % (lead, tag.group(1), HIDDEN, tag.group(3))
    if re.fullmatch(r"</?[A-Za-z]+/?>", bare):
        return line
    marker = next((m for m in ("//", "#", ";") if bare.startswith(m)), "")
    rest = bare[len(marker):]
    cut = min((rest.index(c) for c in "=:" if c in rest), default=-1)
    if cut > 0 and is_name(rest[:cut]) and not is_padded(rest.strip(" \t")):
        return lead + marker + rest[:cut + 1] + hidden_value(rest[cut + 1:])
    if marker:
        words = re.split(r"([ \t]+)", rest)
        return lead + marker + "".join(HIDDEN if len(w) >= SECRET_WORD else w for w in words)
    return lead + HIDDEN


# MARK: What changed


def lines_of(text):
    """The lines of a text, with every kind of line break taken alike and none after a last break."""
    lines = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
    return lines[:-1] if lines and lines[-1] == "" else lines


def changes(old, new):
    """(removed, added): the places of the lines of old that are gone in new, and of those new in new. Lines both
    share in the same order are not changes."""
    start = 0
    while start < min(len(old), len(new)) and old[start] == new[start]:
        start += 1
    end = 0
    while end < min(len(old), len(new)) - start and old[-1 - end] == new[-1 - end]:
        end += 1
    a, b = old[start:len(old) - end], new[start:len(new) - end]
    removed, added = [], []
    if len(a) * len(b) > MOST_PAIRS:
        left = {}
        for line in b:
            left[line] = left.get(line, 0) + 1
        for i, line in enumerate(a):
            if left.get(line, 0) > 0:
                left[line] -= 1
            else:
                removed.append(start + i)
        left = {}
        for line in a:
            left[line] = left.get(line, 0) + 1
        for j, line in enumerate(b):
            if left.get(line, 0) > 0:
                left[line] -= 1
            else:
                added.append(start + j)
        return removed, added
    # The longest run of shared lines, counted from the end, then followed from the start.
    longest = [[0] * (len(b) + 1) for _ in range(len(a) + 1)]
    for i in range(len(a) - 1, -1, -1):
        for j in range(len(b) - 1, -1, -1):
            longest[i][j] = longest[i + 1][j + 1] + 1 if a[i] == b[j] else max(longest[i + 1][j], longest[i][j + 1])
    i = j = 0
    while i < len(a) and j < len(b):
        if a[i] == b[j]:
            i, j = i + 1, j + 1
        elif longest[i + 1][j] >= longest[i][j + 1]:
            removed.append(start + i)
            i += 1
        else:
            added.append(start + j)
            j += 1
    removed += range(start + i, start + len(a))
    added += range(start + j, start + len(b))
    return removed, added


# MARK: Versions


def histories(snapshots):
    """Every file the snapshots hold, with its versions oldest first. snapshots is (date, {name: contents}) in any
    order. A version starts at the first snapshot that holds other contents than the one before it. The file that
    changed last comes first; files that never changed follow, by name."""
    versions = {}
    for date, files in sorted(snapshots, key=lambda s: s[0]):
        for name, contents in files.items():
            seen = versions.setdefault(name, [])
            if not seen or seen[-1][1] != contents:
                seen.append((date, contents))
    changed = sorted((n for n in versions if len(versions[n]) > 1), key=lambda n: (-versions[n][-1][0], n))
    same = sorted(n for n in versions if len(versions[n]) == 1)
    return [(name, versions[name]) for name in changed + same]


# MARK: The cases

STASHED = [(".env", 1), (".env", 2), (".env.local", 1), ("firebase.json", 1), ("prod.env", 12), ("a b.pem", 1)]
FILE_NAMES = [".env", ".env.stashed", ".env.stashed-2", ".env.local.stashed", ".stashed", ".env.stashed-",
              ".env.stashed-x", ".env.stashed-2.stashed", "notes.stashed.txt", ".env.STASHED", ".env.stashed-\u0662"]
LINES = [
    "", "   ", "DATABASE_URL=postgres://localhost/acme", "export API_KEY=abc", "EMPTY=", "SPACED = a value ",
    "  INDENTED=1", "\tTABBED=1", "QUOTED=\"a = b\"", "# a comment", "# API_KEY=old", "#API_KEY=old", "; name = value",
    "# see the notes from Tuesday", "# old key 0123456789abcdefghij kept", "// token: abc", "{", "}", "},", "[", "  ],",
    "  \"api_key\": \"abc\",", "  \"api_key\": \"abc\"", "  \"keys\": {", "  \"list\": [", "  \"none\": {},",
    "name: value", "- name: value", "- value", "block: |", "key: >-", "-----BEGIN PRIVATE KEY-----",
    "MIIEvQIBADANBgkqhkiG9w0BAQEFAASC", "-----END PRIVATE KEY-----", "-----BEGIN secret-----", "<dict>", "</dict>",
    "<true/>", "<key>API_KEY</key>", "\t<string>abc</string>", "<string></string>", "<?xml version=\"1.0\"?>",
    "//registry.npmjs.org/:_authToken=abc", "https://user:secret@example.com", "plainsecret", "=value", ": value",
    "caf\u00e9=value", "x" * 101 + "=value", "A" * 100 + "=value", "multi word name = value", "a(b)=c", "NAME=a,",
    "c2VjcmV0LXZhbHVlLWhlcmU=", "c2VjcmV0LXZhbHVlLQ==", "JBSWY3DPEHPK3PXP====", "# c2VjcmV0LXZhbHVlLWhlcmU=",
    "A_LONG_SETTING_WITH_NO_VALUE=", "shortName=", "aLongSettingInCamelCase=", "NAME==", "NAME= =",
]
CHANGES = [
    ([], []), (["A=1"], ["A=1"]), ([], ["A=1"]), (["A=1"], []), (["A=1", "B=2"], ["A=1", "B=3"]),
    (["A=1", "B=2", "C=3"], ["A=1", "C=3"]), (["A=1", "C=3"], ["A=1", "B=2", "C=3"]),
    (["A=1", "B=2"], ["B=2", "A=1"]), (["", "A=1", "", "B=2"], ["", "A=1", "", "", "B=2"]),
    (["A", "B", "C", "A", "B", "B", "A"], ["C", "B", "A", "B", "A", "C"]),
    (["X", "A=1", "A=1"], ["A=1", "Y", "A=1", "A=1"]), (["A=1", "B=2"], ["C=3", "D=4", "E=5"]),
]
TEXTS = ["", "A=1", "A=1\n", "A=1\nB=2\n", "A=1\r\nB=2\r\n", "A=1\rB=2", "\n", "A=1\n\n", "\n\nA=1"]
SNAPSHOTS = [
    [],
    [(1, {"app/.env": "A=1\n"}), (2, {"app/.env": "A=1\n"})],
    [(3, {"app/.env": "A=2\n", "api/.env": "K=1\n"}), (1, {"app/.env": "A=1\n", "api/.env": "K=1\n"}),
     (2, {"app/.env": "A=1\n", "api/.env": "K=1\n"})],
    # Back to an earlier version counts as a version of its own; a snapshot that holds only some files, as the one a
    # restore saves first, says nothing about the others.
    [(1, {"a/.env": "1", "b/.env": "x"}), (2, {"a/.env": "2", "b/.env": "x"}), (3, {"a/.env": "1"}),
     (4, {"a/.env": "1", "b/.env": "y"}), (5, {"a/.env": "1", "b/.env": "y", "c/.env": "new"})],
]


def build():
    return {
        "hidden": HIDDEN,
        "stashed": [{"name": n, "number": k, "stashed": stash_name(n, k)} for n, k in STASHED],
        "originals": [{"name": n, "original": stashed_from(n)} for n in FILE_NAMES],
        "lines": [{"line": line, "hidden": hidden(line)} for line in LINES],
        "texts": [{"text": t, "lines": lines_of(t)} for t in TEXTS],
        "changes": [dict(zip(("old", "new", "removed", "added"), (old, new) + changes(old, new)))
                    for old, new in CHANGES],
        "histories": [{"snapshots": [{"date": d, "files": f} for d, f in case],
                       "files": [{"name": n, "versions": [{"date": d, "contents": c} for d, c in versions]}
                                 for n, versions in histories(case)]} for case in SNAPSHOTS],
    }


def main():
    text = json.dumps(build(), indent=2, ensure_ascii=False) + "\n"
    if sys.argv[1:] == ["--check"]:
        if not OUT.exists() or OUT.read_text(encoding="utf-8") != text:
            print("make-vectors: %s is not what this script writes. Run: python3 shared/history/make-vectors.py"
                  % OUT.relative_to(ROOT), file=sys.stderr)
            return 1
        print("make-vectors: the history vectors are current")
        return 0
    if sys.argv[1:]:
        print("usage: python3 shared/history/make-vectors.py [--check]", file=sys.stderr)
        return 2
    OUT.write_text(text, encoding="utf-8")
    print("make-vectors: wrote %s" % OUT.relative_to(ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
