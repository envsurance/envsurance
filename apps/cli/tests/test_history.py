# apps/cli/tests/test_history.py (envsurance)
"""Tests of the history of a file: the shared cases every version of Envsurance cuts, marks and hides the same way, the
pages a terminal shows, and the command with the real age, at a terminal and in a pipe."""
import datetime
import json
import subprocess
import unittest
from pathlib import Path

from support import SHARED, RealAge, envsurance


class SharedHistory(unittest.TestCase):
    """shared/history/vectors.json, which the reference implementation writes and every version runs."""

    @classmethod
    def setUpClass(cls):
        with open(SHARED / "history" / "vectors.json", encoding="utf-8") as f:
            cls.vectors = json.load(f)

    def test_values(self):
        self.assertEqual(envsurance.HIDDEN, self.vectors["hidden"])
        self.assertTrue(self.vectors["lines"])
        for case in self.vectors["lines"]:
            with self.subTest(line=case["line"]):
                self.assertEqual(envsurance.hidden(case["line"]), case["hidden"])

    def test_lines_and_changes(self):
        for case in self.vectors["texts"]:
            self.assertEqual(envsurance.lines_of(case["text"]), case["lines"], case["text"])
        self.assertTrue(self.vectors["changes"])
        for case in self.vectors["changes"]:
            with self.subTest(old=case["old"], new=case["new"]):
                found = envsurance.changes(case["old"], case["new"])
                self.assertEqual(found, (case["removed"], case["added"]))

    def test_versions(self):
        self.assertTrue(self.vectors["histories"])
        for case in self.vectors["histories"]:
            backups = [(s["date"], "", [(name, 0o600, 0, text.encode()) for name, text in s["files"].items()])
                       for s in case["snapshots"]]
            found = [{"name": name, "versions": [{"date": moment, "contents": entry[3].decode()}
                                                 for moment, _, entry in versions]}
                     for name, versions in envsurance.histories(backups)]
            self.assertEqual(found, case["files"])


class Pages(unittest.TestCase):
    @staticmethod
    def version(day, contents):
        moment = datetime.datetime(2026, 12, day, 9, 30, 0)
        return moment, Path(envsurance.snapshot_name(moment)), ("app/.env", 0o600, 0, contents)

    def test_two_pages_side_by_side(self):
        versions = [self.version(1, b"A=1\nB=2\n"), self.version(2, b"A=1\nB=3\nC=4\n")]
        shown = envsurance.spread("app/.env", versions, 0, False, 80, False).splitlines()
        self.assertEqual(shown[:2], ["app/.env", "Change 1 of 1"])
        self.assertEqual(shown[3].split("|"), ["Before".ljust(38) + " ", " After"])
        self.assertIn("Saved 2026-12-01 09:30:00", shown[4])
        dots = envsurance.HIDDEN
        self.assertEqual(shown[6:], [("  A=" + dots).ljust(38) + " |   A=" + dots,
                                     ("- B=" + dots).ljust(38) + " | + B=" + dots,
                                     " " * 38 + " | + C=" + dots])
        self.assertIn("+ C=4", envsurance.spread("app/.env", versions, 0, True, 80, False))

    def test_a_narrow_terminal_and_a_long_line(self):
        versions = [self.version(1, b"KEY=" + b"x" * 60), self.version(2, b"KEY=" + b"y" * 60)]
        shown = envsurance.spread("app/.env", versions, 0, True, 40, False)
        self.assertLess(shown.index("Before"), shown.index("After"))
        self.assertTrue(all(len(line) <= 40 for line in shown.splitlines()))
        self.assertEqual(sum(line.count("y") for line in shown.split("After")[1].splitlines()), 60)

    def test_one_version_and_what_is_not_text(self):
        shown = envsurance.spread("app/.env", [self.version(1, b"A=1\n")], 0, False, 80, False)
        self.assertIn("Not changed since it was first backed up", shown)
        self.assertNotIn("Before", shown)
        shown = envsurance.spread("a.p12", [self.version(1, b"\x30\x82\x00"), self.version(2, b"\xff\xfe")], 0, False,
                                  80, False)
        self.assertEqual(shown.count("This file isn't text."), 2)

    def test_nothing_in_a_file_steers_the_terminal(self):
        versions = [self.version(1, b"A=1\n"), self.version(2, b"A=\x1b[2J\x07\tB\n")]
        shown = envsurance.spread("app/\x1b[31m.env", versions, 0, True, 80, False)
        self.assertNotIn("\x1b", shown)
        self.assertIn("A=?[2J?", shown)
        self.assertIn("\x1b[31m- A=", envsurance.spread("app/.env", versions, 0, True, 80, True))

    def test_naming_a_file(self):
        files = [(name, []) for name in ("Developer/app/.env", "Developer/api/.env", "Developer/api/key.pem")]
        for wanted in ("Developer/app/.env", "/Users/someone/Developer/app/.env", "app/.env"):
            self.assertEqual(envsurance.find_file(files, wanted, "/Users/someone")[0], "Developer/app/.env")
        for wanted in (".env", "nothing", "pp/.env"):
            with self.assertRaises(envsurance.Failure):
                envsurance.find_file(files, wanted, "/Users/someone")


class History(RealAge):
    """The command with the real age."""

    def setUp(self):
        super().setUp()
        self.env_file = self.home / "Developer/app/.env"
        for text in ("A=1\n", "A=2\n", "A=2\nB=secret\n"):
            self.env_file.write_text(text)
            self.next_second()
            self.assertEqual(self.backup().returncode, 0)
        self.assertEqual(len(self.snapshots()), 3)

    def history(self, *extra, key=None):
        return self.run_cli("history", "--from", str(self.drive), "--computer", "Test Mac", *extra,
                            key=key or self.identity)

    def test_in_a_pipe(self):
        listed = self.history()
        self.assertEqual(listed.returncode, 0, listed.stderr)
        rows = listed.stdout.splitlines()
        self.assertEqual([row.split() for row in rows][0][0::3], ["3", "Developer/app/.env"])
        self.assertEqual([row.split() for row in rows][1][0::3], ["1", "Developer/api/keys/server.pem"])
        shown = self.history("--file", "app/.env")
        self.assertEqual(shown.returncode, 0, shown.stderr)
        dots = envsurance.HIDDEN
        changes = [line for line in shown.stdout.splitlines() if line[:2] in ("- ", "+ ")]
        self.assertEqual(changes, ["- A=" + dots, "+ A=" + dots, "+ B=" + dots])
        self.assertNotIn("secret", shown.stdout)
        self.assertIn(self.snapshots()[1].name, shown.stdout)
        self.assertIn("+ B=secret", self.history("--file", "app/.env", "--values").stdout)

    def test_other_keys_and_computers(self):
        other = envsurance.identity_from(subprocess.run([self.keygen], capture_output=True, text=True).stdout)
        wrong = self.history(key=other)
        self.assertEqual(wrong.returncode, 1)
        self.assertIn("opens none of these", wrong.stderr)
        # A snapshot that is damaged is passed over and counted, and the others are shown.
        self.snapshots()[0].write_bytes(b"damaged")
        partly = self.history()
        self.assertEqual(partly.returncode, 0)
        self.assertIn("Not shown: 1 snapshot that can't be read.", partly.stderr)
        unknown = self.run_cli("history", "--from", str(self.drive), "--computer", "Nobody", key=self.identity)
        self.assertEqual(unknown.returncode, 1)
        self.assertIn("Test Mac", unknown.stderr)
        # With one computer in the folder, its history shows on any other.
        self.assertEqual(self.run_cli("history", "--from", str(self.drive), key=self.identity).returncode, 0)

    def test_at_a_terminal(self):
        screen = self.at_terminal("history", "--from", str(self.drive), "--computer", "Test Mac", key=self.identity)
        shown = screen.expect("or q to quit: ")
        self.assertIn("1  3 versions   Developer/app/.env", shown)
        screen.type("PEM")
        shown = screen.expect("or q to quit: ")
        self.assertIn("server.pem", shown)
        self.assertNotIn("app/.env", shown)
        screen.type("1")
        shown = screen.expect("is enough): ")
        self.assertIn("Change 2 of 2", shown)
        self.assertIn("+ B=" + envsurance.HIDDEN, shown)
        screen.type("v")
        self.assertIn("+ B=secret", screen.expect("is enough): "))
        screen.type("older")
        shown = screen.expect("is enough): ")
        self.assertIn("Change 1 of 2", shown)
        self.assertIn("- A=1", shown)
        screen.type("o")
        self.assertIn("Change 1 of 2", screen.expect("is enough): "))
        # The version before the first change goes back, like any restore in place.
        screen.type("r")
        screen.expect("before or after? ")
        screen.type("before")
        screen.expect("Type yes to go on: ")
        screen.type("yes")
        screen.expect("Type yes, no or later: ")
        self.assertEqual(self.env_file.read_text(), "A=1\n")
        screen.type("no")
        screen.expect("Press Return to go on: ")
        self.assertEqual(self.env_file.read_text(), "A=2\nB=secret\n")
        screen.type("")
        screen.expect("is enough): ")
        screen.type("f")
        screen.expect("or q to quit: ")
        screen.type("q")
        self.assertEqual(screen.end()[1], 0)


if __name__ == "__main__":
    unittest.main()
