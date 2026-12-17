#!/usr/bin/env python3
# scripts/make-vectors.py (envsurance)
"""Writes the shared test vectors of the file rules from the reference implementation.

Python's fnmatch is the reference for patterns, and the rule and scan logic below is the logic of
the first prototype (envbackup.py, December 2026). Packages/EnvsuranceCore runs the same cases in
Swift, so the two cannot drift apart without a test failing.

    python3 scripts/make-vectors.py            writes the vectors file
    python3 scripts/make-vectors.py --check    fails when the committed file is not what this writes

Standard library only. Writes one file in the repo, and temporary folders it removes.
"""
import fnmatch
import json
import os
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Packages" / "EnvsuranceCore" / "Tests" / "EnvsuranceCoreTests" / "Fixtures" / "vectors.json"

PRESETS = [
    ("env", ".env files", [".env", ".env.*", "*.env"]),
    ("secrets", "Local dev secrets", [".dev.vars", ".envrc", ".secrets", "secrets.json", "secrets.yml",
                                      "secrets.yaml", "secrets.toml"]),
    ("keys", "Keys and certificates", ["*.pem", "*.key", "*.p8", "*.p12", "*.pfx", "*.jks", "*.keystore"]),
    ("registries", "Package registry logins", [".npmrc", ".yarnrc.yml", ".pypirc"]),
    ("cloud", "Cloud and Firebase credentials", ["service-account*.json", "google-services.json",
                                                 "GoogleService-Info.plist", "credentials.json",
                                                 "*-credentials.json", "client_secret*.json"]),
    ("terraform", "Terraform variables", ["*.tfvars"]),
]
NEVER_FILES = ["*.example", "*.sample", "*.template"]
NEVER_FOLDERS = ["node_modules", ".git", ".next", ".nuxt", ".svelte-kit", ".turbo", ".cache", ".venv", "venv",
                 "__pycache__", "dist", "build", "out", "vendor", "Pods", "DerivedData", ".gradle", "target",
                 ".terraform", "coverage"]
MAX_FILE_BYTES = 1024 * 1024

# Pattern and text pairs. The answer comes from fnmatch.fnmatchcase, the reference.
GLOBS = [
    (".env", ".env"), (".env", ".env.local"), (".env.*", ".env.local"), (".env.*", ".env"),
    ("*.env", "prod.env"), ("*.env", ".env"), ("*.env", "prod.env.bak"),
    ("*.pem", "cert.pem"), ("*.pem", "keys/cert.pem"), ("*.pem", "cert.pem.txt"),
    ("service-account*.json", "service-account.json"), ("service-account*.json", "service-account-prod.json"),
    ("service-account*.json", "my-service-account.json"), ("client_secret*.json", "client_secret_123.json"),
    ("*-credentials.json", "aws-credentials.json"), ("*-credentials.json", "credentials.json"),
    ("googleservice-info.plist", "googleservice-info.plist"),
    ("?.env", "a.env"), ("?.env", "ab.env"), ("?.env", ".env"), ("??", "ab"), ("??", "a"),
    ("[abc].env", "b.env"), ("[abc].env", "d.env"), ("[!abc].env", "d.env"), ("[!abc].env", "a.env"),
    ("[a-c]x", "bx"), ("[a-c]x", "dx"), ("[!a-c]x", "dx"), ("[!a-c]x", "ax"),
    ("[]]", "]"), ("[]a]", "a"), ("[!]]", "a"), ("[!]]", "]"), ("[!]", "a"), ("[!]", "!"),
    ("[", "["), ("[abc", "[abc"), ("a[", "a["), ("[]", "[]"),
    ("[-a]", "-"), ("[-a]", "a"), ("[a-]", "-"), ("[a-]", "b"),
    ("[z-a]", "z"), ("[z-a]", "m"), ("[!z-a]", "q"), ("[a--z]", "z"), ("[a--z]", "a"), ("[a--z]", "-"),
    ("[a-c-e]", "b"), ("[a-c-e]", "-"), ("[a-c-e]", "e"), ("[a-c-e]", "d"), ("[ba-a]", "a"), ("[ba-a]", "b"),
    ("[zb-a]", "z"), ("[zb-a]", "b"),
    ("*", ""), ("*", "anything/at/all"), ("**", "x"), ("", ""), ("", "a"), ("a*b*c", "axxbyyc"),
    ("a*b*c", "axxbyy"), ("*a", "aaa"), ("a*a", "a"), ("a*a", "aa"), ("*x*", "abc"), ("*.*", "a.b.c"),
    ("config/*.json", "config/app.json"), ("config/*.json", "app.json"), ("supabase/.env", "supabase/.env"),
    ("apps/*/.env.local", "apps/web/.env.local"), ("apps/*/.env.local", "apps/web/x/.env.local"),
    ("a+b", "a+b"), ("a.b", "axb"), ("(x)", "(x)"), ("a\\b", "a\\b"), ("a|b", "a"), ("^a$", "^a$"),
    ("{a,b}", "a"), ("{a,b}", "{a,b}"), ("[&&]", "&"), ("[~]", "~"),
    ("caf\u00e9*", "caf\u00e9.env"), ("caf?.env", "caf\u00e9.env"), ("\u00fc*", "\u00fcber"),
]

# Texts of the rules file and how the prototype reads them.
RULE_TEXTS = [
    "# Which files to save\n\n.env\n.env.*\n*.env\n\n# Never\n!*.example\n!node_modules/\n",
    "  .ENV.Local  \n\t!Secrets/\n**/supabase/.env\n**/**/x\n/config/*.json/\n",
    "!!double\n! spaced\n!\n/\n**/\n#comment\n   # indented comment\n",
    "a\r\nb/\r\n!c\r\n",
    "deep/er/still/\nsecrets/\n!old-project/\n!apps/legacy/\n",
    "\u00dcber.env\nCAF\u00c9/\n",
]

# Folder trees: the scan from the given roots (inside the tree), and what it selects.
SCANS = [
    {
        "name": "presets in projects, with folders that are never entered",
        "rules": ".env\n.env.*\n*.env\n*.pem\n!*.example\n!*.sample\n!node_modules/\n!.git/\n",
        "roots": [""],
        "dirs": ["empty"],
        "files": {"app/.env": 5, "app/.env.local": 7, "app/.env.example": 3, "app/prod.env": 2,
                  "app/node_modules/pkg/.env": 4, "app/.git/.env": 4, "api/certs/server.pem": 9,
                  "api/README.md": 6, "api/.env.sample": 1},
        "links": {},
    },
    {
        "name": "a folder saved whole, where never rules still win",
        "rules": "secrets/\n!*.example\n",
        "roots": [""],
        "dirs": [],
        "files": {"app/secrets/a.txt": 1, "app/secrets/deep/b.json": 1, "app/secrets/c.example": 1,
                  "app/other/a.txt": 1, "secrets/top.txt": 1, "app/notsecrets/x.txt": 1},
        "links": {},
    },
    {
        "name": "patterns with a slash match the end of the path",
        "rules": "supabase/.env\napps/*/.env.local\n",
        "roots": [""],
        "dirs": [],
        "files": {"proj/supabase/.env": 1, "proj/.env": 1, "proj/supabase/x/.env": 1,
                  "apps/web/.env.local": 1, "apps/web/x/.env.local": 1, "x/apps/api/.env.local": 1},
        "links": {},
    },
    {
        "name": "never folders by name and by path",
        "rules": ".env\n!old-project/\n!apps/legacy/\n",
        "roots": [""],
        "dirs": [],
        "files": {"old-project/.env": 1, "work/old-project/.env": 1, "apps/legacy/.env": 1,
                  "apps/new/.env": 1, "legacy/.env": 1, "x/apps/legacy/.env": 1},
        "links": {},
    },
    {
        "name": "upper and lower case count as the same",
        "rules": ".env\n*.PEM\n!NODE_MODULES/\n",
        "roots": [""],
        "dirs": [],
        "files": {"A/.ENV": 1, "b/Key.pem": 1, "c/Node_Modules/.env": 1, "d/.Env": 1},
        "links": {},
    },
    {
        "name": "symbolic links are never followed and never selected",
        "rules": ".env\n*.pem\n",
        "roots": [""],
        "dirs": [],
        "files": {"real/.env": 1, "elsewhere/inner/.env": 1},
        "links": {"app/.env": "../real/.env", "app/linked": "../elsewhere", "app/broken.pem": "missing.pem"},
    },
    {
        "name": "overlapping watched folders give each file once",
        "rules": ".env\n",
        "roots": ["", "app", "app/sub"],
        "dirs": [],
        "files": {"app/.env": 1, "app/sub/.env": 1, "top/.env": 1},
        "links": {},
    },
]


def parse_rules(text):
    """(saves, is_folder, pattern, depth) for every rule line, as the prototype reads them."""
    rules = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        pattern = line.lstrip("!").strip()
        is_folder = pattern.endswith("/")
        while pattern.startswith("**/"):
            pattern = pattern[3:]
        pattern = pattern.strip("/")
        if pattern:
            rules.append((not line.startswith("!"), is_folder, pattern.lower(), pattern.count("/") + 1))
    return rules


def compile_rules(text):
    groups = {"save_files": [], "save_folders": [], "never_files": [], "never_folders": []}
    for saves, is_folder, pattern, depth in parse_rules(text):
        groups[("save_" if saves else "never_") + ("folders" if is_folder else "files")].append((pattern, depth))
    return groups


def hit(rule, parts):
    pattern, depth = rule
    return len(parts) >= depth and fnmatch.fnmatchcase("/".join(parts[-depth:]), pattern)


def scan(roots, rules):
    """The prototype's scan: every regular file the rules select, as paths. Symbolic links are skipped."""
    found, seen = [], set()
    for root in roots:
        base = Path(root)
        for folder, subfolders, files in os.walk(root):
            here = [part.lower() for part in Path(folder).relative_to(base).parts]
            subfolders[:] = [d for d in subfolders
                             if not any(hit(rule, here + [d.lower()]) for rule in rules["never_folders"])]
            inside = any(hit(rule, here[:i]) for rule in rules["save_folders"] for i in range(1, len(here) + 1))
            for filename in files:
                parts = here + [filename.lower()]
                if not (inside or any(hit(rule, parts) for rule in rules["save_files"])):
                    continue
                if any(hit(rule, parts) for rule in rules["never_files"]):
                    continue
                path = Path(folder) / filename
                if path in seen:
                    continue
                if os.path.isfile(path) and not os.path.islink(path):
                    seen.add(path)
                    found.append(path)
    return found


def run_scan(case):
    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp)
        for d in case["dirs"]:
            (base / d).mkdir(parents=True, exist_ok=True)
        for path, size in case["files"].items():
            target = base / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(b"x" * size)
        for path, link_target in case["links"].items():
            link = base / path
            link.parent.mkdir(parents=True, exist_ok=True)
            os.symlink(link_target, link)
        roots = [str(base / r) if r else str(base) for r in case["roots"]]
        found = scan(roots, compile_rules(case["rules"]))
        return sorted(os.path.relpath(p, base) for p in found)


def build():
    return {
        "globs": [{"pattern": p, "text": t, "match": fnmatch.fnmatchcase(t, p)} for p, t in GLOBS],
        "rules": [{"text": text,
                   "parsed": [{"saves": s, "folder": f, "pattern": p, "depth": d} for s, f, p, d in parse_rules(text)]}
                  for text in RULE_TEXTS],
        "scans": [dict(case, selected=run_scan(case)) for case in SCANS],
        "presets": [{"id": i, "title": t, "patterns": p} for i, t, p in PRESETS],
        "neverFiles": NEVER_FILES,
        "neverFolders": NEVER_FOLDERS,
        "maxFileBytes": MAX_FILE_BYTES,
    }


def main():
    text = json.dumps(build(), indent=2, ensure_ascii=False) + "\n"
    if sys.argv[1:] == ["--check"]:
        if not OUT.exists() or OUT.read_text(encoding="utf-8") != text:
            print("make-vectors: %s is not what this script writes. Run: python3 scripts/make-vectors.py"
                  % OUT.relative_to(ROOT), file=sys.stderr)
            return 1
        print("make-vectors: the vectors are current")
        return 0
    if sys.argv[1:]:
        print("usage: python3 scripts/make-vectors.py [--check]", file=sys.stderr)
        return 2
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(text, encoding="utf-8")
    print("make-vectors: wrote %s" % OUT.relative_to(ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
