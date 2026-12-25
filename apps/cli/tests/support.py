# apps/cli/tests/support.py (envsurance)
"""What the tests of the command line version share: a folder of their own, a limit on how long a test may take, the
real age when this computer has it, and a terminal a test types at."""
import codecs
import faulthandler
import fcntl
import os
import pty
import select
import shutil
import struct
import subprocess
import sys
import tempfile
import termios
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
CLI = HERE.parent / "envsurance.py"
SHARED = HERE.parent.parent.parent / "shared"
# How long a command may take, in seconds, to show what a test waits for, or to end
PATIENCE = 30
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


class Limited(unittest.TestCase):
    """A test that starts commands. It never waits for good: after two minutes Python shows where it stands, and ends
    the run, red."""

    def setUp(self):
        faulthandler.dump_traceback_later(4 * PATIENCE, exit=True)
        # Added first, so it runs last: what a test cleans up is under the limit too
        self.addCleanup(faulthandler.cancel_dump_traceback_later)


class RealAge(Limited):
    """A test that runs the command with the real age, on a home folder and a backup folder of its own."""

    def setUp(self):
        super().setUp()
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

        self.checks = self.base.path / "config" / "envsurance" / "checks.json"
        # The home folder and the settings folder are the test's own, so nothing of this computer's is read or changed.
        self.env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1", HOME=str(self.home),
                        XDG_CONFIG_HOME=str(self.base.path / "config"), TERM="xterm", PYTHONUTF8="1")

    def run_cli(self, *args, key=None):
        command = [sys.executable, str(CLI)] + list(args)
        return subprocess.run(command, input=key, capture_output=True, text=True, encoding="utf-8", env=self.env)

    def at_terminal(self, *args, key=None, columns=100):
        """The command at a terminal, with the key on a pipe when one is given."""
        return Terminal(self, [sys.executable, str(CLI)] + list(args), self.env, key, columns)

    def backup(self, *extra):
        return self.run_cli("backup", "--folder", str(self.home / "Developer"), "--to", str(self.drive),
                            "--recipient", self.recipient, "--computer", "Test Mac", "--home", str(self.home),
                            "--state", str(self.state), *extra)

    def snapshots(self):
        return sorted((self.drive / "Envsurance" / "Test Mac").glob("env-*.tar.gz.age"))

    def next_second(self):
        """Waits until a snapshot can have a name of its own: names go down to the second."""
        now = int(time.time())
        while int(time.time()) == now:
            time.sleep(0.02)


class Terminal:
    """A command at a terminal of its own, which a test reads and types at.

    A terminal ends in two ways. On Linux it stays open while the test holds the command's end of it, which the test
    does, so that nothing the command wrote is lost. On macOS a command can't go until everything it wrote has been
    read, and then its terminal closes for everybody: from there on a read answers at once, with nothing."""

    def __init__(self, test, command, env, piped, columns):
        self.master, self.slave = pty.openpty()
        fcntl.ioctl(self.slave, termios.TIOCSWINSZ, struct.pack("HHHH", 50, columns, 0, 0))

        def own_terminal():
            os.setsid()
            fcntl.ioctl(self.slave, termios.TIOCSCTTY, 0)

        self.process = subprocess.Popen(command, stdin=self.slave if piped is None else subprocess.PIPE,
                                        stdout=self.slave, stderr=self.slave, env=env, preexec_fn=own_terminal)
        test.addCleanup(self.close)
        if piped is not None:
            self.process.stdin.write(piped.encode())
            self.process.stdin.close()
        self.decoder = codecs.getincrementaldecoder("utf-8")(errors="replace")
        self.text = ""

    def read(self):
        """Reads what the command wrote, waiting a moment for it. Returns whether it got anything, which is not the
        same as whether the terminal answered."""
        ready, _, _ = select.select([self.master], [], [], 0.1)
        try:
            data = os.read(self.master, 65536) if ready else b""
        except OSError:
            # How Linux says that a terminal has closed
            data = b""
        # A read can end inside a character, and between the two that end a line
        self.text = (self.text + self.decoder.decode(data)).replace("\r\n", "\n")
        return bool(data)

    def expect(self, wanted):
        """Reads on until `wanted` appears, and returns everything up to its end."""
        end = time.monotonic() + PATIENCE
        while wanted not in self.text:
            has_ended = self.process.poll() is not None
            has_more = self.read()
            if time.monotonic() > end or (has_ended and not has_more):
                raise AssertionError("%r did not come. The terminal shows: %s" % (wanted, self.text))
        cut = self.text.index(wanted) + len(wanted)
        seen, self.text = self.text[:cut], self.text[cut:]
        return seen

    def type(self, text):
        os.write(self.master, (text + "\n").encode())

    def end(self):
        """What is left to read once the command has ended, and its exit code."""
        end = time.monotonic() + PATIENCE
        while self.process.poll() is None:
            self.read()
            if time.monotonic() > end:
                raise AssertionError("The command did not end. The terminal shows: %s" % self.text)
        while self.read():
            pass
        return self.text, self.process.returncode

    def close(self):
        """Ends a command that a failed test left behind, reading on until it has gone."""
        try:
            if self.process.poll() is None:
                self.process.kill()
                self.end()
        finally:
            os.close(self.slave)
            os.close(self.master)
