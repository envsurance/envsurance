<!-- apps/cli/README.md (envsurance) -->
# Envsurance on the command line

One Python script that backs up .env files and keys as post quantum encrypted snapshots, lists them and restores them, in the same [format](../../shared/FORMAT.md) as the Mac app. Use it on a Linux machine or a server, in a scheduled job, or to restore a Mac's backups without the app.

## What you need

- Python 3.9 or later, with nothing installed from outside its standard library.
- age 1.3 or later, for post quantum keys: `brew install age` on a Mac, or the release for your system from [age's releases](https://github.com/FiloSottile/age/releases).

Copy `envsurance.py` anywhere and run it with `python3`, or put it on your `PATH` as `envsurance`.

## Install

From the first release, 0.9.0, on, Homebrew installs it on a Mac or on Linux, with age and Python:

```bash
brew install envsurance/tap/envsurance-cli
```

That puts it on your `PATH` as `envsurance`. Or download `envsurance.py` from [the latest release](https://github.com/envsurance/envsurance/releases/latest), check it against the `SHA256SUMS` file beside it, and run it with `python3`.

## Make a key

Envsurance uses post quantum keys only. If you set up the Mac app, use the key you saved then. Otherwise make one:

```bash
age-keygen
```

Keep the line that starts with `AGE-SECRET-KEY-PQ-1` in your password manager. The line `# public key: age1pq1...` holds the public half, which can only encrypt: backups need that one alone.

## Back up

```bash
python3 envsurance.py backup --folder ~/Developer --to ~/Backups --recipient age1pq1...
```

Every group the Mac app offers is on: .env files, local dev secrets, keys and certificates, package registry logins, cloud credentials and Terraform variables. Choose groups with `--only env,keys`, add your own with `--pattern '*.secret'`, and leave things out with `--skip archive/`. Give `--folder` more than once to look in several folders.

The snapshot goes to `~/Backups/Envsurance/<this computer>/`. A backup with nothing changed since the last one writes nothing, so it's safe to run often, for example from cron:

```cron
*/30 * * * * python3 /usr/local/bin/envsurance.py backup --quiet --folder /srv/app --to /mnt/backups --recipient age1pq1...
```

## List

```bash
python3 envsurance.py list --from ~/Backups
```

Each snapshot shows when it was taken, its size, and whether its encryption is post quantum, which the list reads from the file's header without your key.

## Restore

`restore` reads your key from standard input and from nowhere else: pipe it in, or type it at the prompt, which doesn't show it. The key goes to age through a pipe and is never written to disk.

See what a snapshot holds and how each file compares with this computer:

```bash
pbpaste | python3 envsurance.py restore ~/Backups/Envsurance/Studio/env-2026-12-17_09-30-00.tar.gz.age --list
```

Copy its files into a new folder, changing nothing else:

```bash
python3 envsurance.py restore ~/Backups/Envsurance/Studio/env-2026-12-17_09-30-00.tar.gz.age --to ~/Restored
```

Put files back where they were:

```bash
python3 envsurance.py restore ~/Backups/Envsurance/Studio/env-2026-12-17_09-30-00.tar.gz.age --in-place
```

In place, the files that changed or are missing go back, and `--only Developer/app` limits it to one folder. Before anything is replaced, the current versions are saved as a snapshot of their own, encrypted to the same key, next to the one you restore: restore that one to undo. A file that belongs outside your home folder goes back only with `--outside-home`. With the key on a pipe, add `--yes`, since there's no prompt to confirm.

After pasting your key, clear your clipboard: `pbcopy < /dev/null` on a Mac.

## Test it

```bash
bash apps/cli/scripts/gate.sh
```

The tests run the shared rule cases in [`shared/file-rules`](../../shared/file-rules), which every version of Envsurance runs, and back up and restore through age when it is on your `PATH`.
