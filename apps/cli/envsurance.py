#!/usr/bin/env python3
# apps/cli/envsurance.py (envsurance)
"""Envsurance on the command line: back up .env files and keys as post quantum encrypted snapshots, list them,
restore them, and turn through the versions of each file, in the format shared/FORMAT.md describes, which the Mac
app writes and reads too.

    envsurance.py backup --folder ~/Developer --to ~/Backups --recipient age1pq1...
    envsurance.py list --from ~/Backups
    envsurance.py restore ~/Backups/Envsurance/Studio/env-2026-12-17_09-30-00.tar.gz.age --in-place
    envsurance.py check
    envsurance.py history --from ~/Backups

restore and history read your key from standard input and nowhere else: pipe it in, as in `pbpaste | envsurance.py
history ...`, or type it at the prompt, which does not show it. The key reaches age through a pipe and is never
written to disk, and a classic age key is refused: Envsurance uses post quantum keys only.

restore --in-place saves what it replaces twice: as a snapshot, and, while you are at the terminal, as a plain copy
next to each file, such as .env.stashed, until you say the restore is right. check asks again, when you decide
later.

Python 3.9 or later with its standard library, and age 1.3 or later on the PATH, or named with --age.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import datetime
import functools
import getpass
import gzip
import hashlib
import io
import itertools
import json
import os
import re
import shutil
import socket
import stat
import subprocess
import sys
import tarfile
import time
import uuid
import zlib
from pathlib import Path

VERSION = "0.9.0"

# The groups the Mac app offers, and what every set of rules leaves out. shared/file-rules/vectors.json holds
# a copy, and the tests fail when these drift from it.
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
NEVER_FILES = ["*.example", "*.sample", "*.template", "*.stashed", "*.stashed-*"]
NEVER_FOLDERS = ["node_modules", ".git", ".next", ".nuxt", ".svelte-kit", ".turbo", ".cache", ".venv", "venv",
                 "__pycache__", "dist", "build", "out", "vendor", "Pods", "DerivedData", ".gradle", "target",
                 ".terraform", "coverage"]
MAX_FILE_BYTES = 1024 * 1024
# The most a snapshot may hold once decompressed, as in the Mac app.
MAX_ARCHIVE_BYTES = 512 * 1024 * 1024

APP_FOLDER = "Envsurance"
SNAPSHOT_PREFIX = "env-"
SNAPSHOT_SUFFIX = ".tar.gz.age"
OUTSIDE_HOME = "_outside_home/"
RECIPIENT_PREFIX = "age1pq1"
IDENTITY_PREFIX = "AGE-SECRET-KEY-PQ-1"
CLASSIC_IDENTITY_PREFIX = "AGE-SECRET-KEY-1"
POST_QUANTUM_STANZA = "mlkem768x25519"
AGE_HEADER = "age-encryption.org/v1"
BECH32_ALPHABET = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"
BECH32 = set(BECH32_ALPHABET)
BECH32_VALUES = {c: i for i, c in enumerate(BECH32_ALPHABET)}
BECH32_GENERATOR = (0x3B6A57B2, 0x26508E6D, 0x1EA119FA, 0x3D4233DD, 0x2A1462B3)
# Dashes of every kind and invisible marks, which wrapping or copying a key can change, add or drop. The key's own
# hyphens come back from its prefix.
LOOSE_MARKS = set("-\u2010\u2011\u2012\u2013\u2014\u2212\u00ad\u200b\u2060\ufeff")
# The most pieces a key is put back together from: a narrow column can break it over many lines.
MAXIMUM_PIECES = 12

STASH_SUFFIX = ".stashed"
STASH_FOLDER = "Envsurance stash "
# How many stashed copies of one file can wait at once.
MOST_COPIES = 99
GIT_NOTE = "# Envsurance: copies of files a restore replaced, kept until you have checked it"
GIT_PATTERNS = ["*" + STASH_SUFFIX, "*" + STASH_SUFFIX + "-*"]

# What stands in for a value, always as long, so it doesn't give away how long the value is.
HIDDEN = "\u2022" * 6
# The longest a name before = or : may be. Anything longer is text, not a name.
LONGEST_NAME = 100
# A word of a comment this long or longer is taken for a key.
SECRET_WORD = 16
# The most pairs of lines compared one by one. A file with more has its lines matched by what they say alone.
MOST_PAIRS = 4_000_000
# How many snapshots a history opens at once.
AT_ONCE = 4


class Failure(Exception):
    """A failure the user can act on. Its text is what the command prints."""


class WrongKey(Failure):
    """The snapshot was made with another key."""


# MARK: Patterns, as shared/file-rules/make-vectors.py reads them


def set_end(pattern, i):
    """Where the set whose [ sits just before pattern[i] closes, or -1 when it never closes."""
    j = i
    if j < len(pattern) and pattern[j] == "!":
        j += 1
    if j < len(pattern) and pattern[j] == "]":
        j += 1
    while j < len(pattern) and pattern[j] != "]":
        j += 1
    return j if j < len(pattern) else -1


def set_expression(pattern, i, j):
    """The expression for the set pattern[i:j], the text between [ and ], as Python 3.11 writes it."""
    body = pattern[i:j]
    if "-" not in body:
        inner = body.replace("\\", "\\\\")
    else:
        # Cut at each - that makes a range. A - first in the set, or right after a range, is a character.
        pieces = []
        start = i
        k = i + 2 if pattern[i] == "!" else i + 1
        while True:
            k = pattern.find("-", k, j)
            if k < 0:
                break
            pieces.append(pattern[start:k])
            start = k + 1
            k += 3
        if start < j:
            pieces.append(pattern[start:j])
        else:
            pieces[-1] += "-"
        # A range written backwards holds nothing: both of its ends go.
        for k in range(len(pieces) - 1, 0, -1):
            if pieces[k - 1][-1] > pieces[k][0]:
                pieces[k - 1] = pieces[k - 1][:-1] + pieces[k][1:]
                del pieces[k]
        inner = "-".join(p.replace("\\", "\\\\").replace("-", "\\-") for p in pieces)
    inner = re.sub(r"([&~|])", r"\\\1", inner)
    if not inner:
        return "(?!)"
    if inner == "!":
        return "."
    if inner[0] == "!":
        inner = "^" + inner[1:]
    elif inner[0] in "^[":
        inner = "\\" + inner
    return "[" + inner + "]"


@functools.lru_cache(maxsize=None)
def glob_regex(pattern):
    """The expression of a pattern: * any text, ? one character, [...] one character of a set, [!...] one
    character outside it, anything else as written."""
    parts = []
    i = 0
    while i < len(pattern):
        c = pattern[i]
        i += 1
        if c == "*":
            if not parts or parts[-1] != ".*":
                parts.append(".*")
        elif c == "?":
            parts.append(".")
        elif c == "[" and set_end(pattern, i) >= 0:
            j = set_end(pattern, i)
            parts.append(set_expression(pattern, i, j))
            i = j + 1
        else:
            parts.append(re.escape(c))
    return re.compile("(?s:" + "".join(parts) + ")\\Z")


def matches(text, pattern):
    """Whether text matches pattern, upper and lower case taken as written."""
    return glob_regex(pattern).match(text) is not None


# MARK: Rules and the scan


def parse_rules(text):
    """(saves, is_folder, pattern, depth) for every rule line."""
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
    return len(parts) >= depth and matches("/".join(parts[-depth:]), pattern)


def rules_text(preset_ids=None, patterns=(), skips=()):
    """The rules of a selection, as the Mac app writes them: the presets' patterns and the user's, then what is
    never saved. All presets when none are named."""
    chosen = [p for p in PRESETS if preset_ids is None or p[0] in preset_ids]
    lines = ["# What to save"]
    for _, _, preset_patterns in chosen:
        lines += preset_patterns
    lines += list(patterns)
    lines.append("# Never saved")
    lines += ["!" + p for p in NEVER_FILES] + ["!" + f + "/" for f in NEVER_FOLDERS] + ["!" + s for s in skips]
    return "\n".join(lines) + "\n"


def scan(roots, rules):
    """Every regular file the rules select under the roots, each once. Links are never followed or selected,
    and a folder a never rule names is never entered."""
    found, seen = [], set()
    for root in roots:
        base = Path(root)
        if not base.is_dir():
            raise Failure("There is no folder at %s." % root)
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


# MARK: Names


def entry_name(path, home):
    """A file's name in a snapshot: its path from the home folder, or _outside_home/ and its full path."""
    full = os.path.normpath(os.path.abspath(path))
    base = os.path.normpath(os.path.abspath(home)).rstrip("/") + "/"
    if full.startswith(base) and len(full) > len(base):
        return full[len(base):]
    return OUTSIDE_HOME + full.lstrip("/")


def location(name, home):
    """Where a file of this name goes back to, under `home`."""
    if name.startswith(OUTSIDE_HOME):
        return Path("/" + name[len(OUTSIDE_HOME):])
    return Path(home) / name


def safe_name(name):
    """A name from a snapshot with empty and . parts dropped, or a Failure when it would leave the folder it is
    restored into."""
    parts = [p for p in name.split("/") if p not in ("", ".")]
    if name.startswith("/") or not parts or ".." in parts:
        raise Failure("The snapshot holds a name Envsurance won't restore: %s" % name)
    return "/".join(parts)


def snapshot_name(moment):
    """env-YYYY-MM-DD_HH-MM-SS.tar.gz.age for a moment, in local time."""
    return SNAPSHOT_PREFIX + moment.strftime("%Y-%m-%d_%H-%M-%S") + SNAPSHOT_SUFFIX


def snapshot_date(file_name):
    """When the snapshot named file_name was taken, in local time, or None when the name is not a snapshot's."""
    if not (file_name.startswith(SNAPSHOT_PREFIX) and file_name.endswith(SNAPSHOT_SUFFIX)):
        return None
    stamp = file_name[len(SNAPSHOT_PREFIX):-len(SNAPSHOT_SUFFIX)]
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}", stamp):
        return None
    try:
        return datetime.datetime.strptime(stamp, "%Y-%m-%d_%H-%M-%S")
    except ValueError:
        return None


def computer_folder_name(name):
    """A computer's name made safe as a folder name, as the Mac app makes it."""
    replaced = "".join("-" if c in "/:" else c for c in name).strip()
    visible = replaced.lstrip(".")
    return visible or "Mac"


def this_computer():
    """This computer's name: the Mac's name from System Settings, or the host name elsewhere."""
    if sys.platform == "darwin" and shutil.which("scutil"):
        result = subprocess.run(["scutil", "--get", "ComputerName"], capture_output=True, text=True)
        if result.returncode == 0 and result.stdout.strip():
            return result.stdout.strip()
    return socket.gethostname().split(".")[0] or "Mac"


# MARK: The archive


def fingerprint(entries):
    """What decides whether anything changed: a SHA-256 over each file's name, its permissions and the SHA-256 of
    its contents, the parts the Mac app's fingerprint covers. A file only touched, or saved unchanged, changes
    nothing."""
    hasher = hashlib.sha256()
    for name, mode, _, contents in sorted(entries, key=lambda e: e[0].encode()):
        hasher.update(name.encode() + b"\0" + format(mode & 0o777, "o").encode() + b"\0")
        hasher.update(hashlib.sha256(contents).digest() + b"\n")
    return hasher.hexdigest()


def _ustar_fields(name):
    data = name.encode()
    if any(b == 0 or b >= 0x80 for b in data):
        return None
    if len(data) <= 100:
        return name, ""
    for offset, byte in enumerate(data):
        if byte == 0x2F and 0 < offset <= 155 and 0 < len(data) - offset - 1 <= 100:
            return data[offset + 1:].decode(), data[:offset].decode()
    return None


def _pax_record(key, value):
    body = (" %s=%s\n" % (key, value)).encode()
    total = len(body) + len(str(len(body)))
    while len(str(total)) + len(body) != total:
        total = len(str(total)) + len(body)
    return str(total).encode() + body


def _header(name, prefix, size, mode, seconds, kind):
    block = bytearray(512)

    def put(text, offset, length):
        data = text.encode()[:length]
        block[offset:offset + len(data)] = data

    def octal(value, offset, length):
        digits = format(value, "o")
        put("0" * max(0, length - 1 - len(digits)) + digits, offset, length - 1)

    put(name, 0, 100)
    octal(mode, 100, 8)
    octal(0, 108, 8)
    octal(0, 116, 8)
    octal(size, 124, 12)
    octal(seconds, 136, 12)
    block[156] = kind
    put("ustar", 257, 6)
    put("00", 263, 2)
    put(prefix, 345, 155)
    block[148:156] = b" " * 8
    digits = format(sum(block), "o")
    put("0" * max(0, 6 - len(digits)) + digits, 148, 6)
    block[154] = 0
    block[155] = 0x20
    return bytes(block)


def _padded(data):
    remainder = len(data) % 512
    return data + (b"\0" * (512 - remainder) if remainder else b"")


def tar_make(entries):
    """A tar archive in the POSIX format of (name, mode, mtime, contents) entries, written the way the Mac app
    writes it: ustar, with a pax header for a name ustar has no room for."""
    out = bytearray()
    for index, (name, mode, mtime, contents) in enumerate(entries):
        mode &= 0o777
        seconds = max(0, int(mtime // 1))
        fields = _ustar_fields(name)
        if fields is None:
            record = _pax_record("path", name)
            out += _header("PaxHeader/%d" % index, "", len(record), 0o644, seconds, ord("x"))
            out += _padded(record)
            fallback = "".join(c if ord(c) < 0x80 and c != "\0" else "_" for c in name)
            fields = (fallback[-100:], "")
        out += _header(fields[0], fields[1], len(contents), mode, seconds, ord("0"))
        out += _padded(contents)
    out += b"\0" * 1024
    return bytes(out)


def gzip_compress(data):
    """data in one gzip member, with no name and no time in its header."""
    return gzip.compress(data, compresslevel=9, mtime=0)


def gunzip(data, limit=MAX_ARCHIVE_BYTES):
    """What a gzip member holds, refusing more than `limit` bytes."""
    try:
        with gzip.GzipFile(fileobj=io.BytesIO(data)) as stream:
            out = stream.read(limit + 1)
    except (OSError, EOFError, zlib.error):
        raise Failure("The snapshot opened, but what it holds is not a backup Envsurance can read.")
    if len(out) > limit:
        raise Failure("The snapshot holds more than Envsurance restores at once.")
    return out


def tar_entries(archive):
    """The regular files in a tar archive, as (name, mode, mtime, contents). Folders are passed over. A link or
    any other kind of entry is refused, and so is a name that would leave the folder it is restored into."""
    entries = []
    try:
        with tarfile.open(fileobj=io.BytesIO(archive), mode="r:") as tar:
            for member in tar:
                if member.isdir():
                    continue
                if not member.isreg():
                    raise Failure("The snapshot holds something that is not a file, which Envsurance won't "
                                  "restore: %s" % member.name)
                name = safe_name(member.name)
                stream = tar.extractfile(member)
                contents = stream.read() if stream else b""
                entries.append((name, member.mode & 0o777, int(member.mtime), contents))
    except tarfile.TarError:
        raise Failure("The snapshot opened, but what it holds is not a backup Envsurance can read.")
    return entries


# MARK: Keys and age


def is_recipient(text):
    """Whether text is a post quantum public key, as far as its shape goes."""
    data = text[len(RECIPIENT_PREFIX):]
    return text.startswith(RECIPIENT_PREFIX) and len(data) >= 1000 and all(c in BECH32 for c in data)


def identity_from(pasted):
    """The post quantum key in what was pasted, as age writes it, or None. The paste may hold other lines, such
    as the comments age-keygen writes above the key, and the key itself may come broken over lines or spaces, as a
    PDF, an email or a password manager wraps it."""
    return key_with_prefix(IDENTITY_PREFIX, pasted)


def holds_classic_identity(pasted):
    if key_with_prefix(CLASSIC_IDENTITY_PREFIX, pasted) is not None:
        return True
    return any(line.strip().upper().startswith(CLASSIC_IDENTITY_PREFIX) for line in pasted.splitlines())


def key_with_prefix(prefix, pasted):
    """The first key in pasted that starts with prefix, as age writes it, or None. Each piece between spaces and
    line breaks that starts like an age key is joined with the pieces after it, one at a time, until the join is a
    whole key whose checksum holds. A key with a piece missing or a letter wrong never passes."""
    bare = "".join(c for c in prefix if c not in LOOSE_MARKS)
    hrp = prefix[:-1].lower()
    pieces = ["".join(c for c in piece if c not in LOOSE_MARKS).upper() for piece in pasted.split()]
    for start, first in enumerate(pieces):
        if not first.startswith("AGE"):
            continue
        joined = ""
        for piece in pieces[start:start + MAXIMUM_PIECES]:
            joined += piece
            if not (bare.startswith(joined) or joined.startswith(bare)) or len(joined) > len(bare) + 200:
                break
            if not joined.startswith(bare):
                continue
            data = joined[len(bare):].lower()
            if 40 <= len(data) <= 200 and checksum_holds(hrp, data):
                return prefix + data.upper()
    return None


def checksum_holds(hrp, data):
    """Whether data, the part of a Bech32 string after its separator, ends in a valid checksum for hrp, the part
    before it, both in lower case. age writes its keys in Bech32 (BIP 173), without its length limit."""
    values = [ord(c) >> 5 for c in hrp] + [0] + [ord(c) & 31 for c in hrp]
    for c in data:
        if c not in BECH32_VALUES:
            return False
        values.append(BECH32_VALUES[c])
    check = 1
    for value in values:
        top = check >> 25
        check = ((check & 0x1FFFFFF) << 5) ^ value
        for i, generator in enumerate(BECH32_GENERATOR):
            if (top >> i) & 1:
                check ^= generator
    return check == 1


def stanza_types(start):
    """The type of each recipient stanza in the age header at the start of a file, or None when it does not
    begin with a whole age header."""
    lines = []
    for raw in start.split(b"\n")[:-1]:
        try:
            line = raw.decode()
        except UnicodeDecodeError:
            return None
        lines.append(line)
        if line.startswith("---"):
            break
    else:
        return None
    if not lines or lines[0] != AGE_HEADER or not lines[-1].startswith("--- "):
        return None
    return [line[3:].split(" ")[0] for line in lines[1:] if line.startswith("-> ")]


def is_post_quantum(path):
    """Whether the age file at path holds exactly one recipient stanza, and that stanza is the post quantum one."""
    with open(path, "rb") as f:
        return stanza_types(f.read(16384)) == [POST_QUANTUM_STANZA]


class Age:
    """age and age-keygen, run with data on pipes, so no key and nothing decrypted touches the disk."""

    def __init__(self, path=None):
        found = path or shutil.which("age")
        if not found:
            raise Failure("Envsurance needs age 1.3 or later. Install it, for example with: brew install age")
        self.age = found
        keygen = os.path.join(os.path.dirname(found), "age-keygen")
        self.keygen = keygen if os.path.exists(keygen) else shutil.which("age-keygen")
        result = subprocess.run([self.age, "--version"], capture_output=True, text=True)
        version = re.search(r"(\d+)\.(\d+)", result.stdout or "")
        if result.returncode != 0 or not version or (int(version[1]), int(version[2])) < (1, 3):
            raise Failure("Envsurance needs age 1.3 or later for post quantum keys. %s says %s."
                          % (found, (result.stdout or result.stderr).strip() or "nothing"))

    def encrypt(self, data, recipient, into):
        """Encrypts data to recipient into the open file `into`."""
        result = subprocess.run([self.age, "--encrypt", "--recipient", recipient], input=data, stdout=into,
                                stderr=subprocess.PIPE, env={})
        if result.returncode != 0:
            raise Failure("age did not encrypt the snapshot: %s" % first_line(result.stderr))

    def decrypt(self, path, identity):
        """What the age file at path holds, opened with identity, which reaches age on its standard input."""
        result = subprocess.run([self.age, "--decrypt", "--identity", "-", str(path)],
                                input=(identity + "\n").encode(), capture_output=True, env={})
        if result.returncode != 0:
            message = first_line(result.stderr)
            if "no identity matched" in message:
                raise WrongKey("That key doesn't open this snapshot. Use the key you saved when you set up the "
                               "computer that made it.")
            raise Failure("age did not open the snapshot: %s" % message)
        return result.stdout

    def recipient(self, identity):
        """The public half of identity."""
        if not self.keygen:
            raise Failure("Envsurance needs age-keygen next to age to save the files a restore replaces.")
        result = subprocess.run([self.keygen, "-y"], input=(identity + "\n").encode(), capture_output=True, env={})
        found = result.stdout.decode().strip()
        if result.returncode != 0 or not is_recipient(found):
            raise Failure("That isn't a key Envsurance can use. Check that you copied the whole key.")
        return found


def first_line(data):
    text = data.decode(errors="replace").strip()
    return (text.splitlines() or ["no message"])[0][:300]


# MARK: Files


def private_open(path, flags):
    return os.open(path, flags, 0o600)


def write_snapshot(age, compressed, recipient, folder, moment):
    """Encrypts the compressed archive into folder under the snapshot name for moment, never over a snapshot
    that is there already. Returns the snapshot's path."""
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / snapshot_name(moment)
    if target.exists():
        raise Failure("A snapshot from this second is there already: %s. Try again in a moment." % target.name)
    partial = folder / (".envsurance-%s.partial" % uuid.uuid4().hex)
    try:
        with open(partial, "xb", opener=private_open) as f:
            age.encrypt(compressed, recipient, f)
        if not is_post_quantum(partial):
            raise Failure("The snapshot wasn't kept, because its encryption wasn't post quantum.")
        try:
            # A link fails when the name is taken, so a snapshot is never replaced.
            os.link(partial, target)
        except FileExistsError:
            raise Failure("A snapshot from this second is there already: %s." % target.name)
        except OSError:
            # Some synced folders take no links. The check above makes a clash unlikely, not impossible.
            if target.exists():
                raise Failure("A snapshot from this second is there already: %s." % target.name)
            os.rename(partial, target)
    finally:
        if partial.exists():
            partial.unlink()
    return target


def write_file(contents, mode, mtime, target):
    """Writes one file: a private temporary file beside target, with the file's own permissions, which then
    takes target's place in one step."""
    target.parent.mkdir(parents=True, exist_ok=True)
    temporary = target.parent / (".envsurance-%s.restoring" % uuid.uuid4().hex)
    try:
        fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL, mode & 0o777)
        with os.fdopen(fd, "wb") as f:
            f.write(contents)
        os.chmod(temporary, mode & 0o777)
        os.utime(temporary, (mtime, mtime))
        os.replace(temporary, target)
    finally:
        if temporary.exists():
            temporary.unlink()


def read_entries(files, home, limit=MAX_FILE_BYTES):
    """(name, mode, mtime, contents) for each file, with what was passed over: files over the size limit, and
    files gone or locked since the scan."""
    entries, names, too_large, unreadable = [], set(), 0, 0
    for path in files:
        try:
            info = os.stat(path)
            if info.st_size > limit:
                too_large += 1
                continue
            with open(path, "rb") as f:
                contents = f.read(limit + 1)
        except OSError:
            unreadable += 1
            continue
        if len(contents) > limit:
            too_large += 1
            continue
        name = entry_name(path, home)
        if name in names:
            continue
        names.add(name)
        entries.append((name, stat.S_IMODE(info.st_mode), int(info.st_mtime), contents))
    return entries, too_large, unreadable


def state_file():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return Path(base) / "envsurance" / "state.json"


def load_state(path):
    try:
        with open(path, encoding="utf-8") as f:
            value = json.load(f)
        return value if isinstance(value, dict) else {}
    except (OSError, ValueError):
        return {}


def save_state(path, state):
    """Writes a file of Envsurance's own, readable by this user only."""
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    temporary = path.parent / (".state-%s.json" % uuid.uuid4().hex)
    with open(temporary, "x", encoding="utf-8", opener=private_open) as f:
        json.dump(state, f, indent=2, sort_keys=True)
    os.replace(temporary, path)


def human_size(count):
    size = float(count)
    for unit in ("bytes", "KB", "MB", "GB"):
        if size < 1000 or unit == "GB":
            return ("%d %s" % (size, unit)) if unit == "bytes" else ("%.1f %s" % (size, unit))
        size /= 1000
    return "%d bytes" % count


def plural(count, word):
    return "%d %s%s" % (count, word, "" if count == 1 else "s")


def written(moment):
    return moment.strftime("%Y-%m-%d %H:%M:%S")


def tilde(path):
    """A path as Envsurance shows it: inside the home folder it starts with ~."""
    home = os.path.expanduser("~").rstrip("/")
    return "~" + str(path)[len(home):] if home and str(path).startswith(home + "/") else str(path)


def terminal():
    """What asks the person at the terminal a question and returns the answer, None once they end the input, or None
    when nobody is there. A key that came through a pipe has used up standard input, so then the answers are read from
    the terminal itself."""
    if not sys.stdout.isatty():
        return None
    source = sys.stdin
    if not sys.stdin.isatty():
        try:
            source = open("/dev/tty", encoding="utf-8", errors="replace")
        except OSError:
            return None

    def ask(prompt):
        if source is sys.stdin:
            try:
                return input(prompt).strip()
            except EOFError:
                print()
                return None
        print(prompt, end="", flush=True)
        line = source.readline()
        if not line:
            print()
        return line.strip() if line else None

    return ask


# MARK: Stashed copies


def stash_name(name, number=1):
    """The name of a stashed copy: the file's own name and .stashed, then a number when that name is taken, as
    shared/history/make-vectors.py names it."""
    return name + STASH_SUFFIX if number == 1 else "%s%s-%d" % (name, STASH_SUFFIX, number)


def free_place(path):
    """The first place next to `path` that no earlier copy takes."""
    for number in range(1, MOST_COPIES + 1):
        place = path.with_name(stash_name(path.name, number))
        if not os.path.lexists(place):
            return place
    raise Failure("%s has %d stashed copies already. Answer the restores that wait: envsurance check"
                  % (tilde(path), MOST_COPIES))


def stash(files, parent, home, moment):
    """Copies files a restore is about to replace, readable by this user only: next to each file, or, with `parent`,
    in a new folder in it, under their paths from the home folder. Every file is copied or none is. Returns that
    folder, or None, and for each copy where it is, its file, and that file's permissions."""
    folder = new_folder(Path(os.path.expanduser(parent)).absolute(), moment, STASH_FOLDER) if parent else None
    copies = []
    for path in map(Path, files):
        try:
            info = os.stat(path)
            target = folder / stash_name(entry_name(path, home)) if folder else free_place(path)
            write_file(path.read_bytes(), 0o600, info.st_mtime, target)
        except (OSError, Failure) as error:
            remove_copies(folder, copies)
            if isinstance(error, Failure):
                raise
            raise Failure("Envsurance couldn't stash %s, so nothing was replaced. Stash the files somewhere else with "
                          "--stash-in, or keep no copies with --no-stash." % tilde(path))
        copies.append({"copy": str(target), "file": str(path), "mode": stat.S_IMODE(info.st_mode) & 0o777})
    return folder, copies


def remove_copies(folder, copies):
    """Deletes stashed copies, and the folder made for them unless something else was put in it."""
    for item in copies:
        if os.path.lexists(item["copy"]):
            os.unlink(item["copy"])
    if folder and not any(name != ".DS_Store" for _, _, names in os.walk(folder) for name in names):
        shutil.rmtree(folder, ignore_errors=True)


def git_list(repository):
    """Where a Git repository keeps its private list of what to ignore, info/exclude, or None when that can't be told.
    In a worktree or a submodule .git is a file that names the folder, and a worktree shares its repository's list."""
    git = repository / ".git"
    if git.is_dir():
        return git / "info" / "exclude"
    lines = git.read_text(encoding="utf-8", errors="replace").splitlines()
    if not lines or not lines[0].startswith("gitdir:"):
        return None
    own = repository / lines[0][len("gitdir:"):].strip()
    shared = own / "commondir"
    if shared.is_file():
        own = own / shared.read_text(encoding="utf-8", errors="replace").strip()
    return own / "info" / "exclude"


def hide_from_git(files):
    """Adds the names of stashed copies to the private list of every Git repository that holds one of `files`, which
    is never committed, and returns the files in a repository whose list could not be changed."""
    answers, listed = {}, []
    for path in files:
        repository = next((folder for folder in Path(path).parents if os.path.exists(folder / ".git")), None)
        if repository is None:
            continue
        if repository not in answers:
            try:
                answers[repository] = hide_in(git_list(repository))
            except OSError:
                answers[repository] = False
        if not answers[repository]:
            listed.append(path)
    return listed


def hide_in(place):
    """Adds the names to the list at `place` that are not there yet, after what the user has in it."""
    if place is None:
        return False
    held = place.read_text(encoding="utf-8", errors="surrogateescape") if place.exists() else ""
    missing = [p for p in GIT_PATTERNS if p not in [line.strip() for line in held.splitlines()]]
    if missing:
        place.parent.mkdir(parents=True, exist_ok=True)
        with open(place, "a", encoding="utf-8") as f:
            f.write(("" if not held or held.endswith("\n") else "\n") + "\n".join([GIT_NOTE] + missing) + "\n")
    return True


# MARK: Restores to check


def checks_file():
    return state_file().with_name("checks.json")


def load_checks(path):
    """The restores the user has not checked yet, oldest first."""
    try:
        with open(path, encoding="utf-8") as f:
            value = json.load(f)
    except FileNotFoundError:
        return []
    except (OSError, ValueError):
        value = None
    if not isinstance(value, dict) or value.get("version") != 1:
        raise Failure("Envsurance can't read %s, its list of restores to check. Move it aside, or update Envsurance."
                      % tilde(path))
    return value["checks"]


def save_checks(path, checks):
    save_state(path, {"version": 1, "checks": checks})


def describe(check):
    """What a restore that waits replaced, and where the old versions are."""
    lines = ["Restored %s from the backup of %s:" % tuple(check[k].replace("T", " ") for k in ("restored", "backup"))]
    for item in check["copies"]:
        gone = "" if os.path.lexists(item["copy"]) else ", which is gone"
        lines.append("  %s, the old version stashed at %s%s" % (tilde(item["file"]), tilde(item["copy"]), gone))
    return "\n".join(lines)


def settle(check, args, ask):
    """Asks whether a restore brought back the right files, and does what the user says."""
    one = len(check["copies"]) == 1
    print("Is this the version you wanted?" if one else "Are these the versions you wanted?")
    print("  yes    deletes the stashed %s" % ("copy" if one else "copies"))
    print("  no     puts the old %s back" % ("file" if one else "files"))
    print("  later  leaves both, and asks again when you run: envsurance check")
    answer = (ask("Type yes, no or later: ") or "").lower()
    if answer in ("y", "yes"):
        keep_restored(check, args)
    elif answer in ("n", "no"):
        put_old_back(check, args)
    else:
        print("Left both. To decide, run: envsurance check")


def forget(check, args):
    save_checks(args.checks, [c for c in load_checks(args.checks) if c["id"] != check["id"]])


def keep_restored(check, args):
    """The restore is right: the copies go."""
    remove_copies(check["folder"], check["copies"])
    forget(check, args)
    count = len(check["copies"])
    print("Deleted the stashed copy." if count == 1 else "Deleted %d stashed copies." % count)


def put_old_back(check, args):
    """The restore is wrong: the old files go back. What they replace is saved first, like in every restore, so
    nothing the user changed since is lost."""
    copies = [item for item in check["copies"] if os.path.isfile(item["copy"])]
    if not copies:
        raise Failure("The stashed copies aren't there any more. To get the old files back, restore %s."
                      % (Path(check["snapshots"]) / check["saved"]))
    home = args.home or os.path.expanduser("~")
    saved = save_first([item["file"] for item in copies], home, Age(args.age), check["recipient"],
                       Path(check["snapshots"]))
    for item in copies:
        copy = Path(item["copy"])
        write_file(copy.read_bytes(), item["mode"], copy.stat().st_mtime, Path(item["file"]))
    remove_copies(check["folder"], check["copies"])
    forget(check, args)
    print("Put %s back." % plural(len(copies), "old file"))
    if saved:
        print("What was there is saved as %s." % saved.name)


# MARK: The history of a file, as shared/history/make-vectors.py cuts, marks and hides it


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
    if len(a) * len(b) > MOST_PAIRS:
        return unmatched(a, b, start), unmatched(b, a, start)
    # The longest run of shared lines, counted from the end, then followed from the start.
    longest = [[0] * (len(b) + 1) for _ in range(len(a) + 1)]
    for i in range(len(a) - 1, -1, -1):
        for j in range(len(b) - 1, -1, -1):
            longest[i][j] = longest[i + 1][j + 1] + 1 if a[i] == b[j] else max(longest[i + 1][j], longest[i][j + 1])
    removed, added = [], []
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


def unmatched(lines, others, start):
    """The places, counted from `start`, of the lines that `others` holds fewer of, whatever their order."""
    left = {}
    for line in others:
        left[line] = left.get(line, 0) + 1
    places = []
    for i, line in enumerate(lines):
        if left.get(line, 0) > 0:
            left[line] -= 1
        else:
            places.append(start + i)
    return places


def histories(backups):
    """Every file the backups hold, as (name, versions), with its versions oldest first. backups is (moment, path,
    entries) in any order, and a version (moment, path, entry) of the first backup that holds it. The file that
    changed last comes first; files that never changed follow, by name."""
    versions = {}
    for moment, path, entries in sorted(backups, key=lambda b: (b[0], str(b[1]))):
        for entry in entries:
            seen = versions.setdefault(entry[0], [])
            if not seen or seen[-1][2][3] != entry[3]:
                seen.append((moment, path, entry))
    names = sorted(versions)
    changed = sorted((n for n in names if len(versions[n]) > 1), key=lambda n: versions[n][-1][0], reverse=True)
    return [(n, versions[n]) for n in changed + [n for n in names if len(versions[n]) == 1]]


def open_all(items, identity, age):
    """Opens snapshots, given as (moment, path), in memory, a few at once. Returns (moment, path, entries) for each
    that opened, how many another key made, and how many can't be read."""

    def answer(item):
        try:
            return item + (entries_of(item[1], identity, age),)
        except WrongKey:
            return "other"
        except (Failure, OSError):
            return "unreadable"

    answers = []
    with concurrent.futures.ThreadPoolExecutor(AT_ONCE) as pool:
        for found in pool.map(answer, items):
            answers.append(found)
            if sys.stderr.isatty():
                print("\rOpened %d of %s" % (len(answers), plural(len(items), "backup")), end="", file=sys.stderr)
    if sys.stderr.isatty():
        print(file=sys.stderr)
    return [a for a in answers if isinstance(a, tuple)], answers.count("other"), answers.count("unreadable")


def text_lines(contents):
    """The lines of a file that is text in UTF-8, or None."""
    if b"\0" in contents:
        return None
    try:
        return lines_of(contents.decode("utf-8"))
    except UnicodeDecodeError:
        return None


def printable(text):
    """text as a terminal can show it: a tab as spaces, and a question mark for anything that could steer it."""
    return "".join(c if c.isprintable() else "?" for c in text.expandtabs(4))


def shown_lines(version, shows_values):
    """The lines of a version as they are shown, or what is said of a file that isn't text."""
    lines = text_lines(version[2][3])
    if lines is None:
        return ["This file isn't text. It holds %s." % human_size(len(version[2][3]))]
    return [printable(line if shows_values else hidden(line)) for line in lines]


def page(title, version, changed, sign, shows_values, width):
    """One page of a file's history as (row, whether it changed): a version, when it was saved, and its lines, each
    broken to the page's width, the ones that changed with a sign in front."""
    rows = [(title, False), ("Saved " + written(version[0]), False), ("", False)]
    for place, line in enumerate(shown_lines(version, shows_values)):
        pieces = [line[i:i + width - 2] for i in range(0, len(line), width - 2)] or [""]
        for index, piece in enumerate(pieces):
            is_changed = place in changed
            rows.append(((sign if is_changed and index == 0 else " ") + " " + piece, is_changed))
    return rows


def spread(name, versions, place, shows_values, width, colors):
    """The two pages that are open: the version at `place` and the one after it, side by side, or one above the other
    in a narrow terminal. A file with a single version has one page."""
    title = "%s\n%s" % (printable(name), "Change %d of %d" % (place + 1, len(versions) - 1) if len(versions) > 1
                        else "Not changed since it was first backed up")

    def drawn(row, size, color):
        text = row[0].ljust(size)
        return "\033[%dm%s\033[0m" % (color, text) if colors and row[1] else text

    if len(versions) == 1:
        return "\n".join([title, ""] + [drawn(row, 0, 0) for row in page("", versions[0], (), " ", shows_values,
                                                                         width)[1:]])
    older, newer = versions[place], versions[place + 1]
    removed, added = changes(text_lines(older[2][3]) or [], text_lines(newer[2][3]) or [])
    is_wide = width >= 70
    size = (width - 3) // 2 if is_wide else width
    left = page("Before", older, set(removed), "-", shows_values, size)
    right = page("After", newer, set(added), "+", shows_values, size)
    if not is_wide:
        return "\n".join([title, ""] + [drawn(r, 0, 31) for r in left] + [""] + [drawn(r, 0, 32) for r in right])
    rows = itertools.zip_longest(left, right, fillvalue=("", False))
    return "\n".join([title, ""] + [(drawn(a, size, 31) + " | " + drawn(b, 0, 32)).rstrip() for a, b in rows])


def print_changes(name, versions, shows_values):
    """A file's history for a pipe or a file: each version's date and snapshot, and the lines that changed."""
    print("%s, %s" % (printable(name), plural(len(versions), "version")))
    print("First saved %s in %s" % (written(versions[0][0]), versions[0][1].name))
    for older, newer in zip(versions, versions[1:]):
        print("\nChanged by %s in %s" % (written(newer[0]), newer[1].name))
        old, new = text_lines(older[2][3]), text_lines(newer[2][3])
        if old is None or new is None:
            print("  This file isn't text. It holds %s." % human_size(len(newer[2][3])))
            continue
        shown = shown_lines(older, shows_values), shown_lines(newer, shows_values)
        removed, added = map(set, changes(old, new))
        i = j = 0
        while i < len(old) or j < len(new):
            if i in removed:
                print("- " + shown[0][i])
                i += 1
            elif j in added:
                print("+ " + shown[1][j])
                j += 1
            else:
                i, j = i + 1, j + 1


# MARK: Commands


def command_backup(args):
    if not is_recipient(args.recipient):
        raise Failure("That isn't a post quantum public key. It starts with age1pq1; the key you keep secret "
                      "starts with AGE-SECRET-KEY-PQ-1.")
    home = args.home or os.path.expanduser("~")
    if args.rules:
        with open(args.rules, encoding="utf-8") as f:
            text = f.read()
    else:
        presets = None if not args.only else [p.strip() for p in args.only.split(",") if p.strip()]
        known = {p[0] for p in PRESETS}
        unknown = sorted(set(presets or []) - known)
        if unknown:
            raise Failure("No group named %s. The groups are %s." % (", ".join(unknown), ", ".join(sorted(known))))
        text = rules_text(presets, args.pattern or (), args.skip or ())
    roots = [os.path.abspath(os.path.expanduser(f)) for f in args.folder]
    files = scan(roots, compile_rules(text))
    entries, too_large, unreadable = read_entries(files, home)
    if not entries:
        raise Failure("There's nothing to back up: no file in those folders matches what you chose.")
    computer = computer_folder_name(args.computer or this_computer())
    folder = Path(os.path.expanduser(args.to)) / APP_FOLDER / computer
    print_ = print if not args.quiet else (lambda *a, **k: None)
    place = str(folder.resolve()) if folder.exists() else str(folder)
    marks = load_state(args.state)
    mark = fingerprint(entries)
    if not args.always and marks.get(place) == mark:
        print_("Nothing changed since the last backup to %s: %s." % (folder, plural(len(entries), "file")))
        return 0
    age = Age(args.age)
    target = write_snapshot(age, gzip_compress(tar_make(entries)), args.recipient, folder, datetime.datetime.now())
    marks[str(folder.resolve())] = mark
    save_state(args.state, marks)
    print_("Saved %s: %s." % (target, plural(len(entries), "file")))
    if too_large:
        print_("Left out %s over 1 MB." % plural(too_large, "file"))
    if unreadable:
        print_("Couldn't read %s." % plural(unreadable, "file"))
    return 0


def snapshots_in(picked):
    """Every snapshot in a backup folder, by computer, newest first."""
    app_folder = Path(os.path.expanduser(picked)) / APP_FOLDER
    if not app_folder.is_dir():
        return {}
    found = {}
    for computer in sorted(p for p in app_folder.iterdir() if p.is_dir() and not p.name.startswith(".")):
        items = []
        for path in computer.iterdir():
            moment = snapshot_date(path.name)
            if moment is not None and path.is_file():
                items.append((moment, path))
        found[computer.name] = sorted(items, key=lambda item: (item[0], item[1].name), reverse=True)
    return found


def command_list(args):
    found = snapshots_in(args.source)
    if not found:
        print("No snapshots in %s. Name the folder that holds the Envsurance folder." % args.source)
        return 1
    here = computer_folder_name(args.computer or this_computer())
    for computer, items in found.items():
        print("%s%s" % (computer, " (this computer)" if computer == here else ""))
        for moment, path in items:
            kind = "post quantum" if is_post_quantum(path) else "NOT post quantum"
            print("  %s  %9s  %s  %s" % (moment.strftime("%Y-%m-%d %H:%M:%S"), human_size(path.stat().st_size),
                                         kind, path.name))
    return 0


def read_key(args):
    """The key, from standard input: a pipe, or a prompt that does not show what is typed."""
    if sys.stdin.isatty():
        pasted = getpass.getpass("Paste your key, then press Return: ")
    else:
        pasted = sys.stdin.read()
    identity = identity_from(pasted)
    if identity is None:
        if holds_classic_identity(pasted):
            raise Failure("That's a classic age key. Envsurance uses post quantum keys only.")
        raise Failure("That isn't a key Envsurance can use. Check that you copied the whole key, which starts "
                      "with AGE-SECRET-KEY-PQ-1.")
    return identity


def compare(entries, home):
    """(entry, place, state) for each entry: same, changed or missing on this computer."""
    compared = []
    for entry in entries:
        place = location(entry[0], home)
        if not place.exists():
            state = "missing"
        else:
            try:
                state = "same" if place.read_bytes() == entry[3] else "changed"
            except OSError:
                state = "changed"
        compared.append((entry, place, state))
    return compared


def chosen(entries, only):
    if not only:
        return entries
    wanted = [safe_name(o) for o in only]
    return [e for e in entries if any(e[0] == w or e[0].startswith(w + "/") for w in wanted)]


def new_folder(parent, moment, start="Envsurance restore "):
    """A new folder in parent, named with `start` and a time, readable by this user only."""
    parent.mkdir(parents=True, exist_ok=True)
    base = start + moment.strftime("%Y-%m-%d_%H-%M-%S")
    for number in range(1, 101):
        folder = parent / (base if number == 1 else "%s %d" % (base, number))
        try:
            folder.mkdir(mode=0o700)
            return folder
        except FileExistsError:
            continue
    raise Failure("Envsurance couldn't make a new folder in %s." % parent)


def entries_of(snapshot, identity, age):
    """What the snapshot at this path holds, opened in memory."""
    if not is_post_quantum(snapshot):
        raise Failure("%s isn't a post quantum snapshot, so Envsurance won't open it." % snapshot.name)
    return tar_entries(gunzip(age.decrypt(snapshot, identity)))


def save_first(files, home, age, recipient, folder):
    """Saves a snapshot of `files` as they are now in `folder`, before something replaces them, and returns its path,
    or None when none of them is there. The size a backup leaves files out at does not count here. A file that is
    there and can't be saved stops everything, as nothing may replace it."""
    there = [str(f) for f in files if os.path.lexists(f)]
    entries, _, _ = read_entries(there, home, limit=MAX_ARCHIVE_BYTES)
    saved = {e[0] for e in entries}
    lost = [f for f in there if entry_name(f, home) not in saved]
    if lost:
        raise Failure("Envsurance couldn't save the current version of %s first, so nothing was replaced. Move that "
                      "file aside, then try again." % tilde(lost[0]))
    if not entries:
        return None
    moment = datetime.datetime.now()
    if (folder / snapshot_name(moment)).exists():
        # A snapshot saved within this second has the name. The next second's is free.
        time.sleep(1 - moment.microsecond / 1_000_000)
        moment = datetime.datetime.now()
    return write_snapshot(age, gzip_compress(tar_make(entries)), recipient, folder, moment)


def command_restore(args):
    snapshot = Path(os.path.expanduser(args.snapshot))
    if not snapshot.is_file():
        raise Failure("There is no snapshot at %s." % snapshot)
    moment = snapshot_date(snapshot.name)
    if moment is None:
        raise Failure("%s isn't named like a snapshot: env-YYYY-MM-DD_HH-MM-SS.tar.gz.age." % snapshot.name)
    ask = None if args.yes else terminal()
    if args.in_place and not args.yes and ask is None:
        raise Failure("Restoring in place replaces files, and there is no terminal to ask you at. Add --yes to go "
                      "ahead.")
    age = Age(args.age)
    identity = read_key(args)
    entries = chosen(entries_of(snapshot, identity, age), args.only)
    if not entries:
        raise Failure("No file in the snapshot matches what you named.")
    home = args.home or os.path.expanduser("~")
    if args.list:
        for (name, mode, mtime, contents), place, state in compare(entries, home):
            print("%-8s %9s  %s" % (state, human_size(len(contents)), name))
        return 0
    if not args.in_place:
        folder = new_folder(Path(os.path.expanduser(args.to)), moment)
        for name, mode, mtime, contents in entries:
            write_file(contents, mode, mtime, folder / name)
        print("Restored %s from %s into %s. Nothing else changed."
              % (plural(len(entries), "file"), written(moment), folder))
        return 0
    return restore_in_place(entries, moment, snapshot.parent, identity, age, args, ask)


def restore_in_place(entries, moment, snapshots, identity, age, args, ask):
    """Puts `entries`, from the snapshot of `moment`, back where they were, once the user agrees, when there is
    someone to `ask`. What they replace is saved first, as a snapshot in the folder `snapshots`, and stashed as plain
    copies while the user is at the terminal or when they want it. Returns the exit code."""
    home = args.home or os.path.expanduser("~")
    outside = [e[0] for e in entries if e[0].startswith(OUTSIDE_HOME)]
    if outside and not args.outside_home:
        example = "/" + outside[0][len(OUTSIDE_HOME):]
        raise Failure("%s go back outside your home folder, such as %s. Add --outside-home to put them there, "
                      "or use --only to leave them out." % (plural(len(outside), "file"), example))
    compared = compare(entries, home)
    if not args.all:
        compared = [c for c in compared if c[2] != "same"]
    if not compared:
        print("Every file is the same as on this computer. Nothing to restore.")
        return 0
    replaced = [c for c in compared if c[2] != "missing"]
    missing = len(compared) - len(replaced)
    for (name, _, _, _), place, state in compared:
        print("  %-8s %s" % ("replace" if state != "missing" else "put back", place))
    print("This replaces %s with %s from %s, and puts back %s."
          % (plural(len(replaced), "file"), "its version" if len(replaced) == 1 else "their versions", written(moment),
             plural(missing, "missing file")))
    if ask and (ask("Type yes to go on: ") or "").lower() != "yes":
        print("Nothing changed.")
        return 1
    # Compared again: a file may have changed or appeared while the question was open, and is saved then too.
    compared = compare([c[0] for c in compared], home)
    check = None
    if any(c[2] != "missing" for c in compared):
        recipient = age.recipient(identity)
        saved = save_first([c[1] for c in compared if c[2] != "missing"], home, age, recipient, snapshots)
        print("Saved the current versions first, as %s. Restore it to undo this." % saved.name)
        changed = [c[1] for c in compared if c[2] == "changed"]
        if changed and (args.stash or args.stash_in or (not args.no_stash and sys.stdout.isatty())):
            waiting = load_checks(args.checks)
            now = datetime.datetime.now().replace(microsecond=0)
            folder, copies = stash(changed, args.stash_in, home, now)
            check = {"id": uuid.uuid4().hex, "restored": now.isoformat(), "backup": moment.isoformat(),
                     "snapshots": str(snapshots.resolve()), "saved": saved.name, "recipient": recipient,
                     "folder": str(folder) if folder else None, "copies": copies}
            save_checks(args.checks, waiting + [check])
    for (name, mode, mtime, contents), place, _ in compared:
        write_file(contents, mode, mtime, place)
    print("Restored %s in place." % plural(len(compared), "file"))
    if check:
        print("Stashed the versions it replaced. These copies are not encrypted:")
        for item in check["copies"]:
            print("  " + tilde(item["copy"]))
        listed = hide_from_git([item["copy"] for item in check["copies"]])
        if listed:
            print("Git can list %s, since the repository's info/exclude couldn't be changed. Don't commit them."
                  % ", ".join(tilde(path) for path in listed))
        if ask:
            settle(check, args, ask)
        else:
            print("Once you have checked the restore, run: envsurance check")
    return 0


def command_check(args):
    """Settles the restores that wait: one question each at a terminal, or what --keep or --undo says."""
    waiting = list(reversed(load_checks(args.checks)))
    if not waiting:
        print("No restore waits to be checked.")
        return 0
    numbered = list(enumerate(waiting, 1))
    if args.number is not None:
        if not 1 <= args.number <= len(waiting):
            raise Failure("There is no restore %d. envsurance check --list shows the ones that wait." % args.number)
        numbered = [numbered[args.number - 1]]
    if args.keep or args.undo:
        if len(numbered) > 1:
            raise Failure("%s wait. Name one by its number: envsurance check --list shows them."
                          % plural(len(waiting), "restore"))
        (keep_restored if args.keep else put_old_back)(numbered[0][1], args)
        return 0
    ask = None if args.list else terminal()
    for number, check in numbered:
        print("%d. %s" % (number, describe(check)))
        if ask:
            settle(check, args, ask)
    return 0


def command_history(args):
    """The versions of every file in a computer's snapshots: as a book at a terminal, as lines in a pipe."""
    found = snapshots_in(args.source)
    if not found:
        raise Failure("No snapshots in %s. Name the folder that holds the Envsurance folder." % args.source)
    computer = computer_folder_name(args.computer or this_computer())
    if computer not in found:
        if args.computer or len(found) > 1:
            raise Failure("No snapshots of %s here. Name a computer with --computer: %s."
                          % (computer, ", ".join(found)))
        [computer] = found
    age = Age(args.age)
    identity = read_key(args)
    backups, other, unreadable = open_all(found[computer], identity, age)
    if not backups and other:
        raise WrongKey("That key opens none of these snapshots. Use the key you saved when you set up the computer "
                       "that made them.")
    if not backups:
        raise Failure("None of these snapshots can be read. If they are in the cloud, check that they are downloaded.")
    for count, why in ((other, "made with another key"), (unreadable, "that can't be read")):
        if count:
            print("Not shown: %s %s." % (plural(count, "snapshot"), why), file=sys.stderr)
    files = histories(backups)
    home = args.home or os.path.expanduser("~")
    file = find_file(files, args.file, home) if args.file else None
    ask = None if args.list else terminal()
    if ask:
        return browse(files, file, identity, age, args, ask)
    if file:
        print_changes(file[0], file[1], args.values)
        return 0
    for name, versions in files:
        print("%4d  %s  %s" % (len(versions), written(versions[-1][0]), printable(name)))
    return 0


def find_file(files, wanted, home):
    """The file the user named: by its name in the snapshots, its place on this computer, or the end of its name."""
    names = (wanted, entry_name(os.path.expanduser(wanted), home))
    exact = [f for f in files if f[0] in names]
    ends = exact or [f for f in files if ("/" + f[0]).endswith("/" + wanted.strip("/"))]
    if not ends:
        raise Failure("No snapshot holds %s. Leave --file out to see the files they hold." % wanted)
    if len(ends) > 1:
        raise Failure("%s could be any of these. Name one in full: %s." % (wanted, ", ".join(f[0] for f in ends)))
    return ends[0]


def browse(files, file, identity, age, args, ask):
    """The history at a terminal: the list of files, and the book of the one the user opens, until they quit."""
    wanted = ""
    while True:
        if file is None:
            numbered = [(n, f) for n, f in enumerate(files, 1) if wanted in f[0].lower()]
            if not numbered:
                print("No file has %s in its name." % wanted)
            for number, (name, versions) in numbered:
                print("%4d  %-11s  %s" % (number, plural(len(versions), "version"), printable(name)))
            answer = ask("Type a number to open a file, part of a name to find one, or q to quit: ")
            if answer is None or answer.lower() in ("q", "quit"):
                return 0
            wanted = answer.lower()
            if not answer.isdigit() or not 1 <= int(answer) <= len(files):
                continue
            file = files[int(answer) - 1]
        if not read_book(file, identity, age, args, ask):
            return 0
        file, wanted = None, ""


def read_book(file, identity, age, args, ask):
    """Turns through one file's history. Returns whether to go back to the list of files."""
    name, versions = file
    last = max(0, len(versions) - 2)
    place, shows_values = last, args.values
    has_style = os.environ.get("TERM", "dumb") != "dumb"
    colors = has_style and "NO_COLOR" not in os.environ
    while True:
        width = max(30, shutil.get_terminal_size().columns)
        print(("\033[2J\033[H" if has_style else "\n")
              + spread(name, versions, place, shows_values, width, colors) + "\n")
        answer = ask("older, newer, values, restore, files or quit (the first letter is enough): ")
        letter = "q" if answer is None else answer[:1].lower()
        if letter == "o":
            place = max(0, place - 1)
        elif letter == "n":
            place = min(last, place + 1)
        elif letter == "v":
            shows_values = not shows_values
        elif letter == "r":
            side = "a" if len(versions) == 1 else (ask("Restore which one, before or after? ") or "")[:1].lower()
            if side in ("a", "b"):
                version = versions[min(place + (side == "a"), len(versions) - 1)]
                try:
                    restore_in_place([version[2]], version[0], version[1].parent, identity, age, args, ask)
                except Failure as failure:
                    # The snapshots took the key and a while to open: they stay open.
                    print("envsurance: %s" % failure)
                ask("Press Return to go on: ")
        elif letter in ("f", "q"):
            return letter == "f"


def parser():
    p = argparse.ArgumentParser(
        prog="envsurance",
        description="Back up .env files and keys as post quantum encrypted snapshots, and restore them.",
    )
    p.add_argument("--version", action="version", version="envsurance " + VERSION)
    sub = p.add_subparsers(dest="command", required=True)

    b = sub.add_parser("backup", help="save a snapshot of the files the rules select")
    b.add_argument("--folder", action="append", required=True, help="a folder to look in; give it more than once")
    b.add_argument("--to", required=True, help="the backup folder, which holds the Envsurance folder")
    b.add_argument("--recipient", required=True, help="the post quantum public key, age1pq1...")
    b.add_argument("--only", help="groups to save, such as env,keys; all groups when left out")
    b.add_argument("--pattern", action="append", help="a pattern of your own to save, such as *.secret")
    b.add_argument("--skip", action="append", help="a pattern or folder/ never to save")
    b.add_argument("--rules", help="a rules file to use in place of the groups")
    b.add_argument("--computer", help="the name of this computer's folder; its name when left out")
    b.add_argument("--home", help=argparse.SUPPRESS)
    b.add_argument("--state", type=Path, default=state_file(), help=argparse.SUPPRESS)
    b.add_argument("--always", action="store_true", help="save a snapshot even when nothing changed")
    b.add_argument("--quiet", action="store_true", help="print nothing when all goes well")
    b.add_argument("--age", help="the age program to use")
    b.set_defaults(run=command_backup)

    li = sub.add_parser("list", help="list the snapshots in a backup folder")
    li.add_argument("--from", dest="source", required=True, help="the backup folder")
    li.add_argument("--computer", help=argparse.SUPPRESS)
    li.set_defaults(run=command_list)

    r = sub.add_parser("restore", help="restore a snapshot, reading your key from standard input")
    r.add_argument("snapshot", help="the snapshot, env-YYYY-MM-DD_HH-MM-SS.tar.gz.age")
    where = r.add_mutually_exclusive_group(required=True)
    where.add_argument("--to", help="a folder to restore into: a new folder is made inside it")
    where.add_argument("--in-place", action="store_true", help="put the files back where they were")
    where.add_argument("--list", action="store_true", help="list the files and how each compares, and change nothing")
    r.add_argument("--only", action="append",
                   help="a file or folder in the snapshot to restore; give it more than once")
    r.add_argument("--all", action="store_true", help="in place, also rewrite files that are the same")
    r.add_argument("--outside-home", action="store_true", help="in place, also write files outside your home folder")
    r.add_argument("--yes", action="store_true", help="in place, go ahead without asking")
    add_stash_options(r)
    r.set_defaults(run=command_restore)

    c = sub.add_parser("check", help="say whether a restore in place was right, and settle its stashed copies")
    c.add_argument("number", nargs="?", type=int, help="one restore, by its number in check --list")
    answer = c.add_mutually_exclusive_group()
    answer.add_argument("--list", action="store_true", help="list the restores that wait, and change nothing")
    answer.add_argument("--keep", action="store_true", help="it was right: delete the stashed copies")
    answer.add_argument("--undo", action="store_true", help="it was wrong: put the old files back")
    add_shared_options(c)
    c.set_defaults(run=command_check)

    h = sub.add_parser("history", help="turn through the versions of each file, reading your key from standard input")
    h.add_argument("--from", dest="source", required=True, help="the backup folder")
    h.add_argument("--computer", help="whose snapshots; this computer's when left out")
    h.add_argument("--file", help="the file to open, by its path or the end of it, such as acme/.env")
    h.add_argument("--list", action="store_true", help="list the files and how many versions each has")
    h.add_argument("--values", action="store_true", help="show the values, which are hidden otherwise")
    add_stash_options(h)
    h.set_defaults(run=command_history, all=True, outside_home=True, yes=False)
    return p


def add_stash_options(command):
    """What a command that restores in place can do with the files it replaces."""
    choice = command.add_mutually_exclusive_group()
    choice.add_argument("--stash", action="store_true",
                        help="in place, keep plain copies of the files it replaces next to them until you have checked "
                             "the restore; this is the default at a terminal")
    choice.add_argument("--stash-in", metavar="FOLDER", help="keep those copies in a new folder in FOLDER")
    choice.add_argument("--no-stash", action="store_true", help="keep no such copies")
    add_shared_options(command)


def add_shared_options(command):
    command.add_argument("--home", help=argparse.SUPPRESS)
    command.add_argument("--checks", type=Path, default=checks_file(), help=argparse.SUPPRESS)
    command.add_argument("--age", help="the age program to use")


def main(argv=None):
    args = parser().parse_args(argv)
    try:
        return args.run(args)
    except Failure as failure:
        print("envsurance: %s" % failure, file=sys.stderr)
        return 1
    except OSError as error:
        print("envsurance: %s" % error, file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("envsurance: stopped.", file=sys.stderr)
        return 130


if __name__ == "__main__":
    sys.exit(main())
