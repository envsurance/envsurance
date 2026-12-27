# apps/cli/tests/test_stash.py (envsurance)
"""Tests of what a restore in place does with the files it replaces: the snapshot it saves first, the plain copies it
stashes, how Git is kept from them, and the question whether the restore was right, asked at a terminal and settled
with check."""
import json
import os
import subprocess
import unittest

from support import SHARED, Folder, RealAge, envsurance


class Copies(unittest.TestCase):
    def test_names(self):
        """The shared cases of shared/history/vectors.json, which every version of Envsurance names the same way."""
        with open(SHARED / "history" / "vectors.json", encoding="utf-8") as f:
            cases = json.load(f)["stashed"]
        self.assertTrue(cases)
        for case in cases:
            self.assertEqual(envsurance.stash_name(case["name"], case["number"]), case["stashed"])

    def test_every_file_or_none(self):
        folder = Folder(self)
        folder.write({"app/.env": "A=1\n", "app/.env.stashed": "earlier\n"})
        env = folder.path / "app" / ".env"
        os.chmod(env, 0o644)
        os.utime(env, (1_700_000_000, 1_700_000_000))
        _, [copy] = envsurance.stash([env], None, folder.path, None)
        self.assertEqual(copy, {"copy": str(env) + ".stashed-2", "file": str(env), "mode": 0o644})
        self.assertEqual(os.stat(copy["copy"]).st_mode & 0o777, 0o600)
        self.assertEqual(int(os.stat(copy["copy"]).st_mtime), 1_700_000_000)
        with self.assertRaises(envsurance.Failure):
            envsurance.stash([env, folder.path / "app" / "gone.env"], None, folder.path, None)
        self.assertEqual(sorted(p.name for p in env.parent.iterdir()), [".env", ".env.stashed", ".env.stashed-2"])


class Git(unittest.TestCase):
    """The names go to a repository's private list, once, whatever kind of repository it is."""

    def setUp(self):
        self.folder = Folder(self)

    def hide(self, *files):
        return envsurance.hide_from_git([str(self.folder.path / f) for f in files])

    def lines(self, place):
        return (self.folder.path / place).read_text().splitlines()

    def test_repository(self):
        self.folder.write({"app/.git/info/exclude": "mine", "app/web/.env.stashed": "", "loose/.env.stashed": ""})
        self.assertEqual(self.hide("app/web/.env.stashed", "loose/.env.stashed"), [])
        wanted = ["mine", envsurance.GIT_NOTE, "*.stashed", "*.stashed-*"]
        self.assertEqual(self.lines("app/.git/info/exclude"), wanted)
        self.assertEqual(self.hide("app/web/.env.stashed"), [])
        self.assertEqual(self.lines("app/.git/info/exclude"), wanted)

    def test_worktree_and_submodule(self):
        self.folder.write({
            "main/.git/worktrees/tree/commondir": "../..\n",
            "tree/.git": "gitdir: %s\n" % (self.folder.path / "main/.git/worktrees/tree"),
            "main/.git/modules/sub/config": "",
            "main/sub/.git": "gitdir: ../.git/modules/sub\n",
        })
        self.assertEqual(self.hide("tree/.env.stashed", "main/sub/.env.stashed"), [])
        self.assertIn("*.stashed", self.lines("main/.git/info/exclude"))
        self.assertIn("*.stashed", self.lines("main/.git/modules/sub/info/exclude"))

    def test_a_list_that_can_not_be_changed(self):
        self.folder.write({"app/.git": "not a repository\n", "api/.git/info": "a file where the folder should be"})
        files = [str(self.folder.path / f) for f in ("app/.env.stashed", "api/.env.stashed")]
        self.assertEqual(envsurance.hide_from_git(files), files)


class Checks(RealAge):
    """Restores in place through the command, with the real age, and their answers."""

    def setUp(self):
        super().setUp()
        self.assertEqual(self.backup().returncode, 0)
        [self.first] = self.snapshots()
        self.env_file = self.home / "Developer/app/.env"
        self.copy = self.home / "Developer/app/.env.stashed"
        self.env_file.write_text("A=changed\n")
        os.chmod(self.env_file, 0o640)
        self.next_second()

    def waiting(self):
        return json.loads(self.checks.read_text())["checks"] if self.checks.exists() else []

    def restore(self, *extra):
        return self.run_cli("restore", str(self.first), "--in-place", "--yes", *extra, key=self.identity)

    def test_at_a_terminal(self):
        screen = self.at_terminal("restore", str(self.first), "--in-place")
        screen.expect("Paste your key, then press Return: ")
        screen.type(self.identity)
        shown = screen.expect("Type yes to go on: ")
        self.assertNotIn(self.identity, shown)
        self.assertIn("This replaces 1 file with its version from 20", shown)
        screen.type("yes")
        shown = screen.expect("Type yes, no or later: ")
        self.assertIn("~/Developer/app/.env.stashed", shown)
        self.assertIn("Is this the version you wanted?", shown)
        self.assertEqual(self.env_file.read_text(), "A=1\n")
        self.assertEqual(self.copy.read_text(), "A=changed\n")
        self.assertEqual(self.copy.stat().st_mode & 0o777, 0o600)
        self.assertEqual(self.checks.stat().st_mode & 0o777, 0o600)
        screen.type("later")
        shown, code = screen.end()
        self.assertEqual(code, 0)
        self.assertIn("envsurance check", shown)
        self.assertEqual(len(self.waiting()), 1)
        # The next backup leaves the copy out, as every version of Envsurance does.
        self.next_second()
        self.assertIn("2 files", self.backup("--always").stdout)
        # Asked again with check, and it was right.
        screen = self.at_terminal("check")
        self.assertIn("Restored 20", screen.expect("Type yes, no or later: "))
        screen.type("yes")
        shown, code = screen.end()
        self.assertEqual((code, self.waiting()), (0, []))
        self.assertIn("Deleted the stashed copy.", shown)
        self.assertFalse(self.copy.exists())
        self.assertEqual(self.env_file.read_text(), "A=1\n")

    def test_the_key_on_a_pipe_at_a_terminal(self):
        """The answers come from the terminal, since the key has used up standard input."""
        screen = self.at_terminal("restore", str(self.first), "--in-place", key=self.identity)
        screen.expect("Type yes to go on: ")
        screen.type("no")
        shown, code = screen.end()
        self.assertEqual(code, 1)
        self.assertIn("Nothing changed.", shown)
        self.assertEqual(self.env_file.read_text(), "A=changed\n")

    def test_no_puts_the_old_file_back(self):
        screen = self.at_terminal("restore", str(self.first), "--in-place", "--yes", key=self.identity)
        shown, code = screen.end()
        self.assertEqual(code, 0, shown)
        self.assertIn("run: envsurance check", shown)
        self.assertEqual(self.copy.read_text(), "A=changed\n")
        # The user goes on working in the restored file, which is saved before it goes.
        self.env_file.write_text("A=1\nB=mine\n")
        before = self.snapshots()
        self.next_second()
        screen = self.at_terminal("check")
        screen.expect("Type yes, no or later: ")
        screen.type("no")
        shown, code = screen.end()
        self.assertEqual((code, self.waiting()), (0, []), shown)
        self.assertEqual(self.env_file.read_text(), "A=changed\n")
        self.assertEqual(self.env_file.stat().st_mode & 0o777, 0o640)
        self.assertFalse(self.copy.exists())
        [saved] = [s for s in self.snapshots() if s not in before]
        entries = envsurance.entries_of(saved, self.identity, envsurance.Age(self.age))
        self.assertEqual([(e[0], e[3]) for e in entries], [("Developer/app/.env", b"A=1\nB=mine\n")])

    def test_no_copies_unless_someone_is_there(self):
        done = self.restore()
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertFalse(self.copy.exists())
        self.assertEqual(self.waiting(), [])
        self.assertEqual(self.run_cli("check").stdout, "No restore waits to be checked.\n")
        self.env_file.write_text("A=again\n")
        self.next_second()
        wanted = self.restore("--stash")
        self.assertIn("run: envsurance check", wanted.stdout)
        self.assertEqual(self.copy.read_text(), "A=again\n")
        self.env_file.write_text("A=third\n")
        self.next_second()
        screen = self.at_terminal("restore", str(self.first), "--in-place", "--yes", "--no-stash", key=self.identity)
        self.assertEqual(screen.end()[1], 0)
        self.assertEqual(len(self.waiting()), 1)

    def test_check_from_a_script(self):
        self.assertEqual(self.restore("--stash").returncode, 0)
        self.env_file.write_text("A=second\n")
        self.next_second()
        self.assertEqual(self.restore("--stash").returncode, 0)
        self.assertEqual((self.home / "Developer/app/.env.stashed-2").read_text(), "A=second\n")
        listed = self.run_cli("check", "--list").stdout
        self.assertIn("1. Restored", listed)
        self.assertIn("2. Restored", listed)
        self.assertLess(listed.index(".env.stashed-2"), listed.index(".env.stashed\n"))
        self.assertEqual(self.run_cli("check").stdout, listed)
        both = self.run_cli("check", "--keep")
        self.assertEqual(both.returncode, 1)
        self.assertIn("2 restores wait", both.stderr)
        self.assertEqual(self.run_cli("check", "3", "--keep").returncode, 1)
        self.assertEqual(self.run_cli("check", "1", "--keep").returncode, 0)
        self.assertFalse((self.home / "Developer/app/.env.stashed-2").exists())
        self.next_second()
        undone = self.run_cli("check", "--undo")
        self.assertEqual(undone.returncode, 0, undone.stderr)
        self.assertEqual(self.env_file.read_text(), "A=changed\n")
        self.assertEqual(self.waiting(), [])

    def test_copies_in_a_folder(self):
        old = self.base.path / "Old versions"
        self.assertEqual(self.restore("--stash-in", str(old)).returncode, 0)
        self.assertFalse(self.copy.exists())
        [made] = list(old.iterdir())
        self.assertTrue(made.name.startswith("Envsurance stash "))
        self.assertEqual(made.stat().st_mode & 0o777, 0o700)
        self.assertEqual((made / "Developer/app/.env.stashed").read_text(), "A=changed\n")
        self.assertEqual(self.run_cli("check", "--keep").returncode, 0)
        self.assertEqual(list(old.iterdir()), [])

    def test_copies_that_are_gone(self):
        self.assertEqual(self.restore("--stash").returncode, 0)
        self.copy.unlink()
        self.assertIn("which is gone", self.run_cli("check", "--list").stdout)
        refused = self.run_cli("check", "--undo")
        self.assertEqual(refused.returncode, 1)
        saved = self.waiting()[0]["saved"]
        self.assertIn(saved, refused.stderr)
        self.assertIn(saved, [s.name for s in self.snapshots()])
        self.assertEqual(self.env_file.read_text(), "A=1\n")
        self.assertEqual(self.run_cli("check", "--keep").returncode, 0)
        self.assertEqual(self.waiting(), [])

    def test_nothing_is_replaced_when_the_copies_can_not_be_made(self):
        self.base.write({"taken": "a file"})
        refused = self.restore("--stash-in", str(self.base.path / "taken"))
        self.assertEqual(refused.returncode, 1)
        self.assertEqual(self.env_file.read_text(), "A=changed\n")
        self.checks.parent.mkdir(parents=True)
        self.checks.write_text("not a list")
        self.next_second()
        refused = self.restore("--stash")
        self.assertIn("Move it aside", refused.stderr)
        self.assertEqual(self.env_file.read_text(), "A=changed\n")
        self.assertFalse(self.copy.exists())

    def test_everything_replaced_is_saved_first(self):
        """Even a file over the size a backup leaves files out at; and what can't be saved stops the restore."""
        self.env_file.write_bytes(b"x" * (envsurance.MAX_FILE_BYTES + 1))
        before = self.snapshots()
        self.assertEqual(self.restore().returncode, 0)
        [saved] = [s for s in self.snapshots() if s not in before]
        [entry] = envsurance.entries_of(saved, self.identity, envsurance.Age(self.age))
        self.assertEqual(len(entry[3]), envsurance.MAX_FILE_BYTES + 1)
        self.env_file.unlink()
        self.env_file.mkdir()
        (self.home / "Developer/api/keys/server.pem").write_text("changed\n")
        refused = self.restore()
        self.assertEqual(refused.returncode, 1)
        self.assertIn("nothing was replaced", refused.stderr)
        self.assertEqual((self.home / "Developer/api/keys/server.pem").read_text(), "changed\n")

    def test_git_never_lists_a_copy(self):
        try:
            subprocess.run(["git", "init", "--quiet", str(self.home / "Developer/app")], check=True, env=self.env)
        except (OSError, subprocess.CalledProcessError):
            self.skipTest("no git on this computer")
        self.assertEqual(self.restore("--stash").returncode, 0)
        status = subprocess.run(["git", "-C", str(self.home / "Developer/app"), "status", "--porcelain",
                                 "--untracked-files=all"], capture_output=True, text=True, check=True, env=self.env)
        self.assertIn(".env\n", status.stdout)
        self.assertNotIn("stashed", status.stdout)


if __name__ == "__main__":
    unittest.main()
