<!-- shared/README.md (envsurance) -->
# Shared

What every version of Envsurance uses, whatever it runs on. The Mac app lives in [`apps/macos`](../apps/macos) and the command line version in [`apps/cli`](../apps/cli). A version for another platform gets a folder of its own in `apps/` and builds on what is here.

- [`FORMAT.md`](FORMAT.md): the snapshot format. Every version writes it, every version reads it, and so do age and tar without the app.
- [`file-rules/`](file-rules): which files are backed up. `make-vectors.py` is the reference implementation of the rules, and `vectors.json` holds its answers to every case. Each version runs those cases in its own tests, and each version's gate checks that the file is current.

- [`history/`](history): the name of the copy a restore stashes, and how a file's history is shown: where a line ends, which lines changed between two versions, and what of a line stays hidden until the user asks to see it. `make-vectors.py` is the reference implementation and `vectors.json` holds its answers, as above.

After changing either, change every version and the reference together, then write the cases again:

```bash
python3 shared/file-rules/make-vectors.py
python3 shared/history/make-vectors.py
```
