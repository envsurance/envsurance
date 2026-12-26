# apps/cli/tests/test_support.py (envsurance)
"""Tests of the terminal the other tests type at. It ends one way on Linux and another on macOS, and a test has to see
that end, and all a command wrote, on both."""
import os
import select
import sys
import unittest

from support import Limited, Terminal


class Terminals(Limited):
    def terminal(self, program):
        return Terminal(self, [sys.executable, "-c", program], dict(os.environ, PYTHONUTF8="1"), None, 80)

    def test_the_end_of_a_command(self):
        screen = self.terminal("import sys; input('? '); print('last'); sys.exit(3)")
        self.assertEqual(screen.expect("? "), "? ")
        screen.type("")
        self.assertEqual(screen.end(), ("\nlast\n", 3))

    def test_a_terminal_that_has_closed(self):
        """What macOS does once a command has gone, made here on every system: the terminal always answers, with
        nothing."""
        screen = self.terminal("print('done')")
        self.assertEqual(screen.end(), ("done\n", 0))
        os.close(screen.master)
        screen.master, writing = os.pipe()
        os.close(writing)
        self.assertFalse(screen.read())
        self.assertEqual(screen.end(), ("done\n", 0))
        with self.assertRaises(AssertionError):
            screen.expect("more")

    def test_what_comes_in_pieces(self):
        screen = self.terminal("")
        screen.end()
        os.close(screen.master)
        screen.master, writing = os.pipe()
        for piece in (b"A=\xe2", b"\x80", b"\xa2\r", b"\nB=1"):
            os.write(writing, piece)
            self.assertTrue(screen.read())
        os.close(writing)
        self.assertEqual(screen.text, "A=\u2022\nB=1")

    def test_a_command_left_behind(self):
        """A test that fails leaves its command waiting, with something nobody read."""
        screen = self.terminal("input('? '); print('x' * 500); input()")
        screen.expect("? ")
        screen.type("")
        select.select([screen.master], [], [], 10)
        self.doCleanups()
        self.assertEqual(screen.process.returncode, -9)


if __name__ == "__main__":
    unittest.main()
