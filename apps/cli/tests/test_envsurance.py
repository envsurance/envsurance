# apps/cli/tests/test_envsurance.py (envsurance)
"""Tests of the command line version: the shared rule cases every version runs, the archive and its refusals,
names and keys, and, with age 1.3 or later on the PATH, backups and restores end to end. With
ENVSURANCE_REQUIRE_AGE=1, as in CI, a missing age fails the tests that need it instead of skipping them."""
import gzip
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import unicodedata
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
CLI = HERE.parent / "envsurance.py"
VECTORS = HERE.parent.parent.parent / "shared" / "file-rules" / "vectors.json"
sys.path.insert(0, str(HERE.parent))

import envsurance  # noqa: E402


class Folder:
    """A folder of its own under the temporary directory, removed after the test."""

    def __init__(self, test):
        self.path = Path(tempfile.mkdtemp(prefix="envsurance-test-"))
        test.addCleanup(shutil.rmtree, self.path, True)

    def write(self, files):
        for name, contents in files.items():
            target = self.path / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(contents if isinstance(contents, bytes) else contents.encode())


class SharedCases(unittest.TestCase):
    """shared/file-rules/vectors.json, which the reference implementation writes and every version runs."""

    @classmethod
    def setUpClass(cls):
        with open(VECTORS, encoding="utf-8") as f:
            cls.vectors = json.load(f)

    def test_patterns(self):
        for case in self.vectors["globs"]:
            with self.subTest(pattern=case["pattern"], text=case["text"]):
                self.assertEqual(envsurance.matches(case["text"], case["pattern"]), case["match"])

    def test_rule_texts(self):
        for case in self.vectors["rules"]:
            parsed = [{"saves": s, "folder": f, "pattern": p, "depth": d}
                      for s, f, p, d in envsurance.parse_rules(case["text"])]
            self.assertEqual(parsed, case["parsed"], case["text"])

    def test_scans(self):
        for case in self.vectors["scans"]:
            with self.subTest(case["name"]):
                folder = Folder(self)
                for d in case["dirs"]:
                    (folder.path / d).mkdir(parents=True, exist_ok=True)
                folder.write({path: b"x" * size for path, size in case["files"].items()})
                for path, target in case["links"].items():
                    link = folder.path / path
                    link.parent.mkdir(parents=True, exist_ok=True)
                    os.symlink(target, link)
                roots = [str(folder.path / r) if r else str(folder.path) for r in case["roots"]]
                found = envsurance.scan(roots, envsurance.compile_rules(case["rules"]))
                self.assertEqual(sorted(os.path.relpath(p, folder.path) for p in found), case["selected"])

    def test_groups_and_limits(self):
        presets = [{"id": i, "title": t, "patterns": p} for i, t, p in envsurance.PRESETS]
        self.assertEqual(presets, self.vectors["presets"])
        self.assertEqual(envsurance.NEVER_FILES, self.vectors["neverFiles"])
        self.assertEqual(envsurance.NEVER_FOLDERS, self.vectors["neverFolders"])
        self.assertEqual(envsurance.MAX_FILE_BYTES, self.vectors["maxFileBytes"])


class Archive(unittest.TestCase):
    entries = [
        ("Developer/app/.env", 0o600, 1_800_000_000, b"A=1\n"),
        ("deep/" * 30 + "key.pem", 0o644, 1_800_000_000, b"PEM\n"),
        ("D\u00e9veloppement/cl\u00e9.env", 0o600, 1_800_000_000, b""),
        ("_outside_home/Volumes/Work/.env", 0o640, 1_700_000_000, b"W=1\n"),
    ]

    def test_round_trip(self):
        archive = envsurance.tar_make(self.entries)
        self.assertEqual(len(archive) % 512, 0)
        compressed = envsurance.gzip_compress(archive)
        self.assertEqual(envsurance.tar_entries(envsurance.gunzip(compressed)), self.entries)

    def test_tar_reads_it(self):
        tar = shutil.which("tar")
        if tar is None:
            self.skipTest("no tar on this computer")
        folder = Folder(self)
        snapshot = folder.path / "snapshot.tar.gz"
        snapshot.write_bytes(envsurance.gzip_compress(envsurance.tar_make(self.entries)))
        listed = subprocess.run([tar, "-tzf", str(snapshot)], capture_output=True, check=True)
        # In the C locale, GNU tar prints a byte beyond ASCII as a backslash and three octal digits. bsdtar on Linux
        # does too, then exits with an error, so there this test needs a UTF-8 locale.
        names = [re.sub(rb"\\([0-7]{3})", lambda m: bytes([int(m.group(1), 8)]), line).decode("utf-8")
                 for line in listed.stdout.splitlines()]
        # tar on macOS gives names back in Unicode form D, the form HFS+ kept them in: "é" comes back as "e" and a
        # combining accent. Both forms name the same file, and Swift's strings count them equal, so the names are
        # compared in form C, the form the entries are written in. test_round_trip checks them byte for byte.
        self.assertEqual([unicodedata.normalize("NFC", n) for n in names], [e[0] for e in self.entries])

    def test_refusals(self):
        def archive_with(member, data=b""):
            out = io.BytesIO()
            with tarfile.open(fileobj=out, mode="w", format=tarfile.PAX_FORMAT) as tar:
                tar.addfile(member, io.BytesIO(data) if member.isreg() else None)
            return out.getvalue()

        link = tarfile.TarInfo("Developer/app/.env")
        link.type = tarfile.SYMTYPE
        link.linkname = "/etc/passwd"
        escape = tarfile.TarInfo("../outside.env")
        escape.size = 1
        absolute = tarfile.TarInfo("/etc/x.env")
        absolute.size = 1
        for member in (link, escape, absolute):
            with self.subTest(member.name):
                with self.assertRaises(envsurance.Failure):
                    envsurance.tar_entries(archive_with(member, b"x"))
        self.assertEqual(envsurance.safe_name("./a//b/./c.env"), "a/b/c.env")

    def test_damage_and_size(self):
        compressed = bytearray(envsurance.gzip_compress(envsurance.tar_make(self.entries)))
        compressed[-8] ^= 1
        with self.assertRaises(envsurance.Failure):
            envsurance.gunzip(bytes(compressed))
        with self.assertRaises(envsurance.Failure):
            envsurance.gunzip(gzip.compress(b"x" * 100), limit=10)
        with self.assertRaises(envsurance.Failure):
            envsurance.tar_entries(b"not an archive" * 100)

    def test_fingerprint(self):
        reordered = list(reversed(self.entries))
        self.assertEqual(envsurance.fingerprint(self.entries), envsurance.fingerprint(reordered))
        touched = [(n, m, t + 60, c) for n, m, t, c in self.entries]
        self.assertEqual(envsurance.fingerprint(self.entries), envsurance.fingerprint(touched))
        changed = [(n, m | 0o004, t, c) for n, m, t, c in self.entries]
        self.assertNotEqual(envsurance.fingerprint(self.entries), envsurance.fingerprint(changed))


class Names(unittest.TestCase):
    def test_entry_names(self):
        home = "/Users/someone"
        self.assertEqual(envsurance.entry_name("/Users/someone/Developer/app/.env", home), "Developer/app/.env")
        self.assertEqual(envsurance.entry_name("/Volumes/Work/.env", home), "_outside_home/Volumes/Work/.env")
        self.assertEqual(envsurance.entry_name("/Users/someone2/.env", home), "_outside_home/Users/someone2/.env")
        self.assertEqual(str(envsurance.location("Developer/app/.env", home)), "/Users/someone/Developer/app/.env")
        self.assertEqual(str(envsurance.location("_outside_home/Volumes/Work/.env", home)), "/Volumes/Work/.env")

    def test_snapshot_names(self):
        import datetime
        moment = datetime.datetime(2026, 12, 17, 9, 30, 0)
        name = envsurance.snapshot_name(moment)
        self.assertEqual(name, "env-2026-12-17_09-30-00.tar.gz.age")
        self.assertEqual(envsurance.snapshot_date(name), moment)
        for bad in ("env-2026-13-01_00-00-00.tar.gz.age", "env-2026-12-1_00-00-00.tar.gz.age", "notes.txt"):
            self.assertIsNone(envsurance.snapshot_date(bad), bad)

    def test_computer_folder(self):
        self.assertEqual(envsurance.computer_folder_name(" a/b:c "), "a-b-c")
        self.assertEqual(envsurance.computer_folder_name("..hidden"), "hidden")
        self.assertEqual(envsurance.computer_folder_name("  "), "Mac")


def made_key(prefix, payload):
    """A key in age's form around payload, with a checksum that holds, so that no key is kept in the repo. The
    encoder is written apart from the one in envsurance.py, so each checks the other."""
    alphabet = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"
    hrp = prefix[:-1].lower()
    groups, acc, bits = [], 0, 0
    for byte in payload:
        acc, bits = (acc << 8) | byte, bits + 8
        while bits >= 5:
            bits -= 5
            groups.append((acc >> bits) & 31)
    if bits:
        groups.append((acc << (5 - bits)) & 31)
    check = 1
    for value in [ord(c) >> 5 for c in hrp] + [0] + [ord(c) & 31 for c in hrp] + groups + [0] * 6:
        top = check >> 25
        check = ((check & 0x1FFFFFF) << 5) ^ value
        for i, generator in enumerate((0x3B6A57B2, 0x26508E6D, 0x1EA119FA, 0x3D4233DD, 0x2A1462B3)):
            if (top >> i) & 1:
                check ^= generator
    check ^= 1
    checksum = [(check >> 5 * (5 - i)) & 31 for i in range(6)]
    return prefix + "".join(alphabet[g] for g in groups + checksum).upper()


class Keys(unittest.TestCase):
    identity = made_key("AGE-SECRET-KEY-PQ-1", bytes(range(1, 33)))
    classic = made_key("AGE-SECRET-KEY-1", bytes(range(33, 65)))

    def test_identity(self):
        pasted = "# created: today\n# public key: age1pq1...\n  " + self.identity.lower() + "  \n"
        self.assertEqual(envsurance.identity_from(pasted), self.identity)
        self.assertIsNone(envsurance.identity_from("AGE-SECRET-KEY-PQ-1SHORT"))
        # The shape of a key, with a checksum that does not hold.
        self.assertIsNone(envsurance.identity_from("AGE-SECRET-KEY-PQ-1" + "Q" * 58))
        self.assertIsNone(envsurance.identity_from(self.classic))
        self.assertTrue(envsurance.holds_classic_identity(self.classic))
        self.assertTrue(envsurance.holds_classic_identity("note\nAGE-SECRET-KEY-1" + "Q" * 58))
        self.assertFalse(envsurance.holds_classic_identity(self.identity))

    def test_wrapped_identity(self):
        key = self.identity
        head, middle, tail = key[:15], key[15:62], key[62:]
        wrapped = [
            head + "\n" + middle + "\n" + tail,
            head + " " + middle + " " + tail,
            head[:-1] + "\n" + middle + "\r\n" + tail,
            key.replace("-", "\u2011"),
            key[:40] + "\u00ad\n" + key[40:],
            "# public key: age1pq1abc\n" + key.lower() + "\nMade on December 17, 2026",
            head + "\n" + middle + "\n" + tail + "\nMade on December 17, 2026",
        ]
        for pasted in wrapped:
            with self.subTest(pasted=pasted[:20]):
                self.assertEqual(envsurance.identity_from(pasted), key)
                self.assertFalse(envsurance.holds_classic_identity(pasted))
        self.assertIsNone(envsurance.identity_from(head + "\n" + middle))
        self.assertIsNone(envsurance.identity_from(key[:-1]))
        self.assertIsNone(envsurance.identity_from(key[:-1] + ("P" if key[-1] == "Q" else "Q")))
        self.assertTrue(envsurance.holds_classic_identity(self.classic[:15] + "\n" + self.classic[15:]))

    def test_checksums(self):
        self.assertTrue(envsurance.checksum_holds("a", "2uel5l"))
        self.assertTrue(envsurance.checksum_holds("abcdef", "qpzry9x8gf2tvdw0s3jn54khce6mua7lmqqqxw"))
        self.assertTrue(envsurance.checksum_holds("split", "checkupstagehandshakeupstreamerranterredcaperred2y9e3w"))
        self.assertFalse(envsurance.checksum_holds("abcdef", "qpzry9x8gf2tvdw0s3jn54khce6mua7lmqqqxx"))
        self.assertFalse(envsurance.checksum_holds("a", "2uel5b"))

    def test_recipient(self):
        self.assertTrue(envsurance.is_recipient("age1pq1" + "q" * 1200))
        self.assertFalse(envsurance.is_recipient("age1" + "q" * 58))
        self.assertFalse(envsurance.is_recipient("age1pq1" + "b" * 1200))

    def test_stanzas(self):
        pq = b"age-encryption.org/v1\n-> mlkem768x25519 abc\nAAAA\n--- mac\nbinary"
        classic = b"age-encryption.org/v1\n-> X25519 abc\nAAAA\n--- mac\nbinary"
        two = b"age-encryption.org/v1\n-> mlkem768x25519 a\nA\n-> X25519 b\nB\n--- mac\n"
        self.assertEqual(envsurance.stanza_types(pq), ["mlkem768x25519"])
        self.assertEqual(envsurance.stanza_types(classic), ["X25519"])
        self.assertEqual(envsurance.stanza_types(two), ["mlkem768x25519", "X25519"])
        self.assertIsNone(envsurance.stanza_types(b"not age\n--- x\n"))
        self.assertIsNone(envsurance.stanza_types(b"age-encryption.org/v1\n-> mlkem768x25519 a\n"))


def find_age():
    """age and age-keygen when age 1.3 or later is on the PATH, or why not."""
    age = shutil.which("age")
    keygen = shutil.which("age-keygen")
    if not age or not keygen:
        return None, "age is not on the PATH"
    try:
        envsurance.Age(age)
    except envsurance.Failure as failure:
        return None, str(failure)
    return (age, keygen), ""


class EndToEnd(unittest.TestCase):
    """Backups and restores through the command, with the real age."""

    def setUp(self):
        tools, why = find_age()
        if tools is None:
            if os.environ.get("ENVSURANCE_REQUIRE_AGE") == "1":
                self.fail("these tests need age 1.3 or later: " + why)
            self.skipTest(why)
        self.age, self.keygen = tools
        made = subprocess.run([self.keygen], capture_output=True, text=True, check=True).stdout
        self.identity = envsurance.identity_from(made)
        self.recipient = next(line.split(": ", 1)[1] for line in made.splitlines()
                              if line.startswith("# public key: "))
        self.base = Folder(self)
        self.home = self.base.path / "home"
        self.drive = self.base.path / "Drive"
        self.state = self.base.path / "state.json"
        self.base.write({
            "home/Developer/app/.env": "A=1\n",
            "home/Developer/app/.env.example": "A=\n",
            "home/Developer/app/node_modules/pkg/.env": "N=1\n",
            "home/Developer/api/keys/server.pem": "PEM\n",
            "home/Developer/api/huge.env": b"x" * (envsurance.MAX_FILE_BYTES + 1),
            "home/Developer/api/src/main.py": "print()\n",
        })
        os.chmod(self.home / "Developer/app/.env", 0o600)

    def run_cli(self, *args, key=None):
        command = [sys.executable, str(CLI)] + list(args)
        return subprocess.run(command, input=key, capture_output=True, text=True,
                              env=dict(os.environ, PYTHONDONTWRITEBYTECODE="1"))

    def backup(self, *extra):
        return self.run_cli("backup", "--folder", str(self.home / "Developer"), "--to", str(self.drive),
                            "--recipient", self.recipient, "--computer", "Test Mac", "--home", str(self.home),
                            "--state", str(self.state), *extra)

    def snapshots(self):
        return sorted((self.drive / "Envsurance" / "Test Mac").glob("env-*.tar.gz.age"))

    def test_backup_list_and_restore(self):
        first = self.backup()
        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertIn("2 files", first.stdout)
        self.assertIn("Left out 1 file over 1 MB", first.stdout)
        [snapshot] = self.snapshots()
        self.assertTrue(envsurance.is_post_quantum(snapshot))
        self.assertEqual(snapshot.stat().st_mode & 0o777, 0o600)
        again = self.backup()
        self.assertIn("Nothing changed", again.stdout)
        self.assertEqual(len(self.snapshots()), 1)

        listed = self.run_cli("list", "--from", str(self.drive), "--computer", "Test Mac")
        self.assertEqual(listed.returncode, 0, listed.stderr)
        self.assertIn("Test Mac (this computer)", listed.stdout)
        self.assertIn("post quantum", listed.stdout)

        shown = self.run_cli("restore", str(snapshot), "--list", "--home", str(self.home), key=self.identity)
        self.assertEqual(shown.returncode, 0, shown.stderr)
        self.assertIn("Developer/app/.env", shown.stdout)
        self.assertIn("same", shown.stdout)

        out = self.base.path / "Restored"
        copied = self.run_cli("restore", str(snapshot), "--to", str(out), key=self.identity)
        self.assertEqual(copied.returncode, 0, copied.stderr)
        [folder] = list(out.iterdir())
        self.assertTrue(folder.name.startswith("Envsurance restore "))
        self.assertEqual((folder / "Developer/app/.env").read_text(), "A=1\n")
        self.assertEqual((folder / "Developer/app/.env").stat().st_mode & 0o777, 0o600)
        self.assertEqual((folder / "Developer/api/keys/server.pem").read_text(), "PEM\n")
        self.assertFalse((folder / "Developer/app/.env.example").exists())

    def test_in_place_saves_what_it_replaces(self):
        self.assertEqual(self.backup().returncode, 0)
        [snapshot] = self.snapshots()
        (self.home / "Developer/app/.env").write_text("A=changed\n")
        (self.home / "Developer/api/keys/server.pem").unlink()
        refused = self.run_cli("restore", str(snapshot), "--in-place", "--home", str(self.home), key=self.identity)
        self.assertEqual(refused.returncode, 1)
        self.assertIn("--yes", refused.stderr)
        time.sleep(1.1)
        done = self.run_cli("restore", str(snapshot), "--in-place", "--yes", "--home", str(self.home),
                            key=self.identity)
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn("replaces 1 file", done.stdout)
        self.assertIn("puts back 1 missing file", done.stdout)
        self.assertEqual((self.home / "Developer/app/.env").read_text(), "A=1\n")
        self.assertEqual((self.home / "Developer/api/keys/server.pem").read_text(), "PEM\n")
        undo = [s for s in self.snapshots() if s != snapshot]
        self.assertEqual(len(undo), 1)
        opened = envsurance.Age(self.age).decrypt(undo[0], self.identity)
        saved = envsurance.tar_entries(envsurance.gunzip(opened))
        self.assertEqual([(e[0], e[3]) for e in saved], [("Developer/app/.env", b"A=changed\n")])

    def test_wrong_and_classic_keys(self):
        self.assertEqual(self.backup().returncode, 0)
        [snapshot] = self.snapshots()
        other = envsurance.identity_from(subprocess.run([self.keygen], capture_output=True, text=True).stdout)
        wrong = self.run_cli("restore", str(snapshot), "--list", key=other)
        self.assertEqual(wrong.returncode, 1)
        self.assertIn("doesn't open this snapshot", wrong.stderr)
        classic = self.run_cli("restore", str(snapshot), "--list", key="AGE-SECRET-KEY-1" + "Q" * 58)
        self.assertEqual(classic.returncode, 1)
        self.assertIn("classic", classic.stderr)

    def test_classic_snapshots_and_recipients_are_refused(self):
        refused = self.backup()
        self.assertEqual(refused.returncode, 0)
        classic_key = subprocess.run([self.keygen, "-pq=false"], capture_output=True, text=True)
        if classic_key.returncode != 0:
            self.skipTest("this age-keygen makes no classic keys")
        recipient = next(line.split(": ", 1)[1] for line in classic_key.stdout.splitlines()
                         if line.startswith("# public key: "))
        bad = self.run_cli("backup", "--folder", str(self.home / "Developer"), "--to", str(self.drive),
                           "--recipient", recipient, "--computer", "Test Mac", "--home", str(self.home),
                           "--state", str(self.state), "--always")
        self.assertEqual(bad.returncode, 1)
        self.assertIn("post quantum", bad.stderr)
        folder = self.drive / "Envsurance" / "Test Mac"
        classic_file = folder / "env-2001-01-01_00-00-00.tar.gz.age"
        with open(classic_file, "wb") as f:
            subprocess.run([self.age, "-e", "-r", recipient], input=b"x", stdout=f, stderr=subprocess.DEVNULL,
                           check=True)
        opened = self.run_cli("restore", str(classic_file), "--list", key=self.identity)
        self.assertEqual(opened.returncode, 1)
        self.assertIn("isn't a post quantum snapshot", opened.stderr)


if __name__ == "__main__":
    unittest.main()
