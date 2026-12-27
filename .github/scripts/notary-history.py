#!/usr/bin/env python3
# .github/scripts/notary-history.py (envsurance)
"""Turns what `xcrun notarytool history --output-format json` prints into a short report in Markdown.

    python3 .github/scripts/notary-history.py HISTORY.json

Lists the newest 20 submissions with the time they were sent (UTC), the file and Apple's answer, then says in one line
what to do next. .github/workflows/notary.yml runs it. Reads one file and prints; Python 3.9 or later, nothing else.
"""

import json
import sys

SHOWN = 20
WAITING = "In Progress"
ACCEPTED = "Accepted"


def next_step(submissions):
    """What to do, going by the newest answer Apple has given."""
    answered = [one for one in submissions if one.get("status") != WAITING]
    if not submissions:
        return "Apple has no file of this team yet. Release sends the first one."
    if not answered:
        return (
            "Apple has not answered yet. The first files of a new developer team can wait for a day or more, and "
            "sending more of them doesn't make it faster. Look again in a few hours."
        )
    if answered[0].get("status") == ACCEPTED:
        return "Apple has accepted a file of this team, so later ones take minutes. Run Release again."
    return "Apple refused the newest file it looked at. The run of Release that sent it shows Apple's log of why."


def cell(text):
    """`text` for a cell of a Markdown table."""
    return str(text).replace("|", "\\|").replace("\n", " ")


def report(history):
    submissions = sorted(history.get("history", []), key=lambda one: one.get("createdDate", ""), reverse=True)
    lines = ["## What Apple's notary service says", "", next_step(submissions), ""]
    if submissions:
        lines += ["| Sent (UTC) | File | Apple's answer | Submission |", "| --- | --- | --- | --- |"]
        for one in submissions[:SHOWN]:
            sent = one.get("createdDate", "")[:16].replace("T", " ")
            columns = (sent, one.get("name", ""), one.get("status", ""), one.get("id", ""))
            lines.append("| " + " | ".join(cell(column) for column in columns) + " |")
    return "\n".join(lines) + "\n"


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: python3 .github/scripts/notary-history.py HISTORY.json")
    with open(sys.argv[1], encoding="utf-8") as file:
        sys.stdout.write(report(json.load(file)))


if __name__ == "__main__":
    main()
