# apps/macos/scripts/test_ask_apple.py (envsurance)
"""ask-apple.sh: a command that asks one of Apple's servers runs again when that server gave no answer, and only then."""

import re
import unittest

from testing.standins import SCRIPTS, StandIns

REPO = SCRIPTS.parent.parent.parent

# What a release runs, and the commands in it that ask one of Apple's servers
RELEASE = [
    SCRIPTS / "sign-release.sh",
    SCRIPTS / "make-dmg.sh",
    SCRIPTS / "notarize.sh",
    REPO / ".github/workflows/release.yml",
]
ASKS_APPLE = re.compile(r"\bcodesign\b.*\s--timestamp(?!=none)|\bxcrun (?:notarytool|stapler)\b")

SIGN = f'. "{SCRIPTS}/ask-apple.sh"; again timestamp codesign --timestamp Envsurance.app'

NO_TIMESTAMP = {"err": "Envsurance.app: A timestamp was expected but was not found.\n", "code": 1}
NO_SERVICE = {"err": "Envsurance.app: The timestamp service is not available.\n", "code": 1}
SIGNED = {"err": "Envsurance.app: signed app bundle\n"}


class Again(StandIns):
    def test_a_command_that_works_runs_once(self) -> None:
        self.answers(codesign=[SIGNED])
        done = self.run_bash("-c", SIGN)
        self.assertEqual((done.returncode, done.stderr), (0, SIGNED["err"]))
        self.assertEqual(self.calls("codesign"), [["--timestamp", "Envsurance.app"]])
        self.assertEqual(self.waits(), [])

    def test_no_answer_is_asked_for_again(self) -> None:
        self.answers(codesign=[NO_TIMESTAMP, NO_SERVICE, SIGNED])
        done = self.run_bash("-c", SIGN)
        self.assertEqual(done.returncode, 0)
        self.assertEqual(len(self.calls("codesign")), 3)
        self.assertEqual(self.waits(), [15, 30])
        self.assertIn("Trying again in 15 seconds", done.stderr)

    def test_a_refusal_is_final(self) -> None:
        self.answers(codesign=[{"err": "Envsurance.app: errSecInternalComponent\n", "code": 3}, SIGNED])
        done = self.run_bash("-c", SIGN)
        self.assertEqual(done.returncode, 3)
        self.assertEqual(len(self.calls("codesign")), 1)
        self.assertEqual(self.waits(), [])
        self.assertIn("errSecInternalComponent", done.stderr)
        self.assertNotIn("no answer", done.stderr)

    def test_five_tries_and_then_it_says_that_nothing_is_wrong(self) -> None:
        self.answers(codesign=[NO_TIMESTAMP])
        done = self.run_bash("-c", SIGN, GITHUB_ACTIONS="true")
        self.assertEqual(done.returncode, 75)
        self.assertEqual(len(self.calls("codesign")), 5)
        self.assertEqual(self.waits(), [15, 30, 60, 120])
        self.assertIn("Nothing has to be corrected", done.stderr)
        self.assertIn("::error title=Apple gave no answer::", done.stderr)

    def test_the_output_is_that_of_the_last_try_alone(self) -> None:
        self.answers(submit=[{"out": "half an answer", "err": "Error: HTTP status code: 503.\n", "code": 69}, {"out": "{}"}])
        done = self.run_bash("-c", f'. "{SCRIPTS}/ask-apple.sh"; again notary xcrun notarytool submit')
        self.assertEqual((done.returncode, done.stdout), (0, "{}"))
        self.assertIn("half an answer", done.stderr)

    def test_what_the_notary_service_says_when_it_cannot_answer_and_when_it_refuses(self) -> None:
        for said, tries in {
            'Error: HTTPError(statusCode: nil, error: Error Domain=NSURLErrorDomain Code=-1001 "The request timed out."': 5,
            "Error: HTTPError(statusCode: Optional(503), error: nil)": 5,
            "Error: HTTP status code: 500. Internal server error. Please try again at a later time.": 5,
            "Error: The operation couldn't be completed. (SotoS3.S3ErrorType.multipart error 1.)": 5,
            "Error: HTTPClientError.deadlineExceeded": 5,
            "Error: HTTP status code: 401. Unauthenticated": 1,
            "Error: HTTP status code: 403. A required agreement is missing or has expired.": 1,
            "Error: No Keychain password item found for profile: envsurance-notary": 1,
        }.items():
            with self.subTest(said):
                (self.state / "calls").unlink(missing_ok=True)
                self.answers(submit=[{"err": said, "code": 1}])
                self.run_bash("-c", f'. "{SCRIPTS}/ask-apple.sh"; again notary xcrun notarytool submit')
                self.assertEqual(len(self.calls("submit")), tries)

    def test_a_server_it_does_not_know(self) -> None:
        self.answers(codesign=[NO_TIMESTAMP])
        done = self.run_bash("-c", f'. "{SCRIPTS}/ask-apple.sh"; again clock codesign')
        self.assertNotEqual(done.returncode, 0)
        self.assertIn("there is no server called clock", done.stderr)

    def test_a_release_asks_apple_in_no_other_way(self) -> None:
        for path in RELEASE:
            text = path.read_text(encoding="utf-8")
            commands = [line.strip() for line in text.replace("\\\n", " ").splitlines() if ASKS_APPLE.search(line)]
            commands = [line for line in commands if not line.startswith("#")]
            self.assertTrue(commands, f"{path.name} asks nothing any more: take it out of RELEASE")
            for command in commands:
                # notarize.sh: one function holds the request, and the scripts above ask with it
                if command.startswith("ask() {"):
                    continue
                with self.subTest(command[:80]):
                    self.assertRegex(command, r"\bagain (?:timestamp|notary|ticket) ")

    def test_it_leaves_nothing_behind(self) -> None:
        self.answers(codesign=[NO_TIMESTAMP, SIGNED])
        self.run_bash("-c", SIGN)
        self.assertEqual(self.left_behind(), [])


if __name__ == "__main__":
    unittest.main()
