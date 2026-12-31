# apps/macos/scripts/test_notarize.py (envsurance)
"""notarize.sh, from sending the file to the ticket on it, with Apple's servers answering late, badly or not at all."""

import unittest

from testing.standins import SCRIPTS, StandIns

ID = "2efe2717-52ef-43a5-96dc-0797e4ca1041"

# What notarytool said on 30 December 2026, when Apple's server left the first request of a release without an answer
TIMED_OUT = {
    "err": 'Error: HTTPError(statusCode: nil, error: Error Domain=NSURLErrorDomain Code=-1001 "The request timed out." '
    "UserInfo={NSErrorFailingURLStringKey=https://appstoreconnect.apple.com/notary/v2/submissions?})\n",
    "code": 1,
    "takes": 60,
}
SENT = {"out": f'{{"id":"{ID}","message":"Successfully uploaded file","path":"Envsurance.zip"}}'}
SPCTL = {"err": "Envsurance: accepted\nsource=Notarized Developer ID\n"}
DONE = {"out": "The staple and validate action worked!\n"}
NO_TICKET = {
    "out": 'CloudKit query for Envsurance.app (2/6eed) failed due to "Record not found".\n'
    "Could not find base64 encoded ticket in response for 2/6eed\nThe staple and validate action failed! Error 65.\n",
    "code": 65,
}


def status(word: str, takes: int = 0) -> "dict[str, object]":
    """What Apple says of the submission."""
    return {"out": f'{{"id":"{ID}","name":"Envsurance.zip","status":"{word}"}}', "takes": takes}


class Notarize(StandIns):
    def setUp(self) -> None:
        super().setUp()
        self.given = self.folder / "given"
        (self.given / "Envsurance.app/Contents").mkdir(parents=True)
        (self.given / "Envsurance-0.9.0.dmg").write_text("an image")
        (self.given / "release.keychain-db").write_text("")

    def notarize(self, name: str = "Envsurance.app", **more: str) -> "tuple[int, str]":
        done = self.run_bash(
            str(SCRIPTS / "notarize.sh"),
            str(self.given / name),
            "envsurance-notary",
            str(self.given / "release.keychain-db"),
            **more,
        )
        self.assertEqual(self.left_behind(), ["given"])
        return done.returncode, done.stdout + done.stderr

    def scene(self, **requests: "list[dict[str, object]]") -> None:
        """Everything works at once, apart from what the test says."""
        usual = {"submit": [SENT], "info": [status("Accepted")], "staple": [DONE], "validate": [DONE], "spctl": [SPCTL]}
        self.answers(**{**usual, **requests})

    def test_accepted_at_the_first_question(self) -> None:
        self.scene()
        code, said = self.notarize()
        self.assertEqual(code, 0, said)
        self.assertIn("notarize: Envsurance.app is notarized, stapled and accepted by Gatekeeper", said)
        self.assertEqual([len(self.calls(name)) for name in ("submit", "info", "staple", "validate")], [1, 1, 1, 1])
        self.assertEqual(self.waits(), [])

    def test_the_first_request_times_out(self) -> None:
        self.scene(submit=[TIMED_OUT, SENT])
        code, said = self.notarize()
        self.assertEqual(code, 0, said)
        self.assertEqual(len(self.calls("submit")), 2)
        self.assertEqual(self.waits(), [15])

    def test_a_question_that_times_out_is_asked_again_for_the_same_submission(self) -> None:
        self.scene(info=[status("In Progress"), TIMED_OUT, TIMED_OUT, status("Accepted")])
        code, said = self.notarize()
        self.assertEqual(code, 0, said)
        self.assertEqual(len(self.calls("submit")), 1)
        self.assertEqual([call[2] for call in self.calls("info")], [ID] * 4)

    def test_no_answer_at_all_is_not_a_refusal(self) -> None:
        self.scene(submit=[TIMED_OUT])
        code, said = self.notarize(GITHUB_ACTIONS="true")
        self.assertEqual(code, 1)
        self.assertEqual(len(self.calls("submit")), 5)
        self.assertEqual(self.calls("info"), [])
        self.assertIn("Apple's server gave no answer in 5 tries. Nothing has to be corrected.", said)
        self.assertIn("notarize: Envsurance.app was not sent to Apple", said)
        self.assertNotIn("did not accept", said)

    def test_a_refused_request_ends_it_at_once(self) -> None:
        refusal = "Error: HTTP status code: 403. A required agreement is missing or has expired."
        self.scene(submit=[{"err": refusal, "code": 69}])
        code, said = self.notarize()
        self.assertEqual(code, 1)
        self.assertEqual(len(self.calls("submit")), 1)
        self.assertIn(refusal, said)
        self.assertNotIn("gave no answer", said)

    def test_a_file_apple_does_not_accept(self) -> None:
        self.scene(info=[status("Invalid")], log=[{"writes": '{"issues":["not signed with a Developer ID"]}'}])
        code, said = self.notarize()
        self.assertEqual(code, 1)
        self.assertIn("not signed with a Developer ID", said)
        self.assertIn(f"Apple did not accept Envsurance.app (status: Invalid, submission: {ID})", said)
        self.assertEqual(self.calls("staple"), [])

    def test_still_in_line_after_45_minutes(self) -> None:
        self.scene(info=[status("In Progress", takes=280)])
        code, said = self.notarize(GITHUB_ACTIONS="true")
        self.assertEqual(code, 1)
        self.assertEqual(len(self.calls("info")), 10)
        self.assertIn(f"Apple has not answered yet for Envsurance.app (submission {ID})", said)
        self.assertIn("::error title=Apple has not answered yet::", said)

    def test_the_ticket_is_not_there_at_once(self) -> None:
        self.scene(staple=[NO_TICKET, NO_TICKET, DONE], validate=[NO_TICKET, DONE])
        code, said = self.notarize()
        self.assertEqual(code, 0, said)
        self.assertEqual(self.waits(), [15, 30, 15])

    def test_a_disk_image_goes_as_it_is(self) -> None:
        self.scene()
        code, said = self.notarize("Envsurance-0.9.0.dmg")
        self.assertEqual(code, 0, said)
        self.assertEqual(self.calls("submit")[0][2], str(self.given / "Envsurance-0.9.0.dmg"))
        self.assertIn("open", self.calls("spctl")[0])


if __name__ == "__main__":
    unittest.main()
