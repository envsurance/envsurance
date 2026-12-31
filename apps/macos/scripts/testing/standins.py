# apps/macos/scripts/testing/standins.py (envsurance)
"""Stand-ins for the tools a release asks Apple's servers with, so the scripts that call them can be tested anywhere.

Each test gets a folder of its own with a `bin` that goes first on the PATH. It holds `xcrun`, `codesign` and `spctl`,
which say what the test told them to say, and `sleep` and `date`, which share a clock of their own: a wait of two
minutes takes no time, and a script that looks at the clock sees the two minutes gone. `plutil` and `ditto` are the
Mac's own on a Mac, and stand-ins elsewhere.
"""

import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent

# The bash that ships with macOS, 3.2, which is what the scripts are written for. Elsewhere, the system's own.
BASH = "/bin/bash"

# xcrun, codesign and spctl. A call takes the next answer of its list: codesign and spctl have one each, and xcrun has
# one for each request, such as submit for `xcrun notarytool submit`. The last answer of a list is given again and again.
ASKS = '''#!{python}
import json, pathlib, sys

state = pathlib.Path({state!r})
tool = pathlib.Path(sys.argv[0]).name
request = sys.argv[2] if tool == "xcrun" else tool
with open(state / "calls", "a") as calls:
    calls.write(json.dumps([request, *sys.argv[1:]]) + "\\n")
answers = json.loads((state / "answers.json").read_text())
if not answers.get(request):
    sys.exit(f"the test has no answer for {{request}}")
answer = answers[request].pop(0) if len(answers[request]) > 1 else answers[request][0]
(state / "answers.json").write_text(json.dumps(answers))
clock = state / "clock"
clock.write_text(str(int(clock.read_text()) + answer.get("takes", 0)))
if "writes" in answer:
    # xcrun notarytool log SUBMISSION PATH
    pathlib.Path(sys.argv[4]).write_text(answer["writes"])
sys.stdout.write(answer.get("out", ""))
sys.stderr.write(answer.get("err", ""))
sys.exit(answer.get("code", 0))
'''

SLEEP = '''#!/bin/sh
echo "$1" >> '{state}/sleeps'
echo $(($(cat '{state}/clock') + $1)) > '{state}/clock'
'''

DATE = '''#!/bin/sh
[ "$1" = +%s ] || exec /bin/date "$@"
cat '{state}/clock'
'''

PLUTIL = '''#!{python}
import json, sys

# plutil -extract KEY raw -o - FILE
try:
    print(json.load(open(sys.argv[-1]))[sys.argv[2]])
except (KeyError, ValueError):
    sys.exit(1)
'''

DITTO = '''#!/bin/sh
# ditto -c -k --keepParent FROM TO
[ -d "$4" ] && echo zipped > "$5"
'''


class StandIns(unittest.TestCase):
    """A test whose commands find the stand-ins before the tools they stand for."""

    def setUp(self) -> None:
        self.folder = Path(tempfile.mkdtemp(prefix="envsurance-scripts-"))
        self.addCleanup(shutil.rmtree, self.folder)
        self.state = self.folder / "state"
        self.bin = self.folder / "bin"
        self.state.mkdir()
        self.bin.mkdir()
        (self.state / "clock").write_text("1798000000")
        self.answers()
        for name in ("xcrun", "codesign", "spctl"):
            self._tool(name, ASKS)
        self._tool("sleep", SLEEP)
        self._tool("date", DATE)
        if shutil.which("plutil") is None:
            self._tool("plutil", PLUTIL)
        if shutil.which("ditto") is None:
            self._tool("ditto", DITTO)

    def _tool(self, name: str, text: str) -> None:
        path = self.bin / name
        path.write_text(text.format(python=sys.executable, state=str(self.state)))
        path.chmod(path.stat().st_mode | stat.S_IXUSR)

    def answers(self, **requests: "list[dict[str, object]]") -> None:
        """What each request gets, one answer after the other: what it prints, its exit code, and the seconds it takes."""
        (self.state / "answers.json").write_text(json.dumps(requests))

    def run_bash(self, *arguments: str, **more: str) -> "subprocess.CompletedProcess[str]":
        """Runs /bin/bash with these arguments, and what `more` adds to its environment."""
        environment = {key: value for key, value in os.environ.items() if key != "GITHUB_ACTIONS"}
        environment["PATH"] = f"{self.bin}{os.pathsep}{environment['PATH']}"
        environment["TMPDIR"] = str(self.folder)
        environment.update(more)
        return subprocess.run(
            [BASH, *arguments],
            cwd=self.folder,
            env=environment,
            capture_output=True,
            text=True,
            timeout=120,
            check=False,
        )

    def calls(self, request: str) -> "list[list[str]]":
        """The calls for this request, each with its arguments."""
        path = self.state / "calls"
        lines = path.read_text().splitlines() if path.exists() else []
        return [call[1:] for call in map(json.loads, lines) if call[0] == request]

    def waits(self) -> "list[int]":
        """The seconds of each wait, in order."""
        path = self.state / "sleeps"
        return [int(line) for line in path.read_text().split()] if path.exists() else []

    def left_behind(self) -> "list[str]":
        """What the scripts left in their temporary folder."""
        return sorted(path.name for path in self.folder.iterdir() if path not in (self.state, self.bin))
