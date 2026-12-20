#!/usr/bin/env python3
# apps/macos/scripts/check-entitlement-files.py (envsurance)
"""Checks that the entitlements files of the three kinds of build agree. Config/Envsurance.entitlements is what the
gate's ad hoc build carries. Config/Envsurance-Release.entitlements, for a release, and
Config/Envsurance-Test.entitlements, for a test copy on a developer's Mac, hold exactly the same keys and values,
plus three: the team's application identifier, its team identifier, and the link to envsurance.com for passkeys,
which is webcredentials:envsurance.com in a release and the same in developer mode in a test copy. The bundle
identifier in project.yml has to be the one the identifiers name.

scripts/gate.conf runs it before anything is built. Python 3.9 or later, standard library only."""
import plistlib
import re
import sys
from pathlib import Path

TEAM = "23AGGU6WG5"
BUNDLE = "com.envsurance.app"
LINK = "webcredentials:envsurance.com"
KINDS = {
    "Envsurance-Release.entitlements": [LINK],
    "Envsurance-Test.entitlements": [LINK + "?mode=developer"],
}


def load(path):
    with path.open("rb") as handle:
        value = plistlib.load(handle)
    if not isinstance(value, dict):
        raise ValueError(f"{path.name} does not hold a dictionary")
    return value


def main():
    app = Path(__file__).resolve().parent.parent
    config = app / "Config"
    spec = (app / "project.yml").read_text(encoding="utf-8")
    problems = []
    if not re.search(r"^\s*PRODUCT_BUNDLE_IDENTIFIER:\s*" + re.escape(BUNDLE) + r"\s*$", spec, re.MULTILINE):
        problems.append(f"project.yml does not give the app the bundle identifier {BUNDLE}")
    base = load(config / "Envsurance.entitlements")
    for name, domains in KINDS.items():
        expected = dict(base)
        expected["com.apple.application-identifier"] = f"{TEAM}.{BUNDLE}"
        expected["com.apple.developer.team-identifier"] = TEAM
        expected["com.apple.developer.associated-domains"] = domains
        actual = load(config / name)
        for key in sorted(set(expected) | set(actual)):
            if key not in actual:
                problems.append(f"{name} lacks {key}")
            elif key not in expected:
                problems.append(f"{name} holds {key}, which Envsurance.entitlements and the link do not")
            elif actual[key] != expected[key]:
                problems.append(f"{name} gives {key} the value {actual[key]!r}, not {expected[key]!r}")
    if problems:
        for problem in problems:
            print(f"check-entitlement-files: {problem}", file=sys.stderr)
        return 1
    print("check-entitlement-files: the release and test copy files are Envsurance.entitlements plus the link to "
          "envsurance.com")
    return 0


if __name__ == "__main__":
    sys.exit(main())
