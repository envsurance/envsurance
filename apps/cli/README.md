<!-- apps/cli/README.md (envsurance) -->
# Envsurance on the command line

One Python script that backs up .env files and keys as post quantum encrypted snapshots, lists them, restores them and shows how each file changed, in the same [format](../../shared/FORMAT.md) as the Mac app. Use it on a Linux machine or a server, in a scheduled job, or to restore a Mac's backups without the app.

## What you need

- Python 3.9 or later, with nothing installed from outside its standard library.
- age 1.3 or later, for post quantum keys: `brew install age` on a Mac, or the release for your system from [age's releases](https://github.com/FiloSottile/age/releases).

Copy `envsurance.py` anywhere and run it with `python3`, or put it on your `PATH` as `envsurance`.

## Install

Homebrew installs it on a Mac or on Linux, with age and Python:

```bash
brew install envsurance/tap/envsurance-cli
```

The first time, Homebrew asks whether to trust Envsurance. Press `y` to go on. That puts it on your `PATH` as `envsurance`. Or download `envsurance.py` from [the latest release](https://github.com/envsurance/envsurance/releases/latest), check it against the `SHA256SUMS` file beside it, and run it with `python3`.

## Make a key

Envsurance uses post quantum keys only. If you set up the Mac app, use the key you saved then. Otherwise make one. age 1.3 makes a post quantum key only when asked, with `-pq`; later versions always do:

```bash
age-keygen -pq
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

In place, the files that changed or are missing go back, and `--only Developer/app` limits it to one folder. It shows what it will do and asks first; where there's no terminal to ask at, add `--yes`. Before anything is replaced, the current versions are saved as a snapshot of their own, encrypted to the same key, next to the one you restore: restore that one to undo. A file that belongs outside your home folder goes back only with `--outside-home`.

After pasting your key, clear your clipboard: `pbcopy < /dev/null` on a Mac.

## Check a restore

At a terminal, a restore in place also stashes a plain copy of each file it replaces, next to the file: `.env` stays as `.env.stashed`, readable by you alone. Then it asks whether these are the versions you wanted:

- `yes` deletes the copies.
- `no` puts the old files back, after it saves what is there now as a snapshot.
- `later` leaves both, so you can run your project first.

`check` asks again, for every restore that still waits:

```bash
python3 envsurance.py check
```

In a script, `check --list` lists them, and `check --keep` or `check --undo` answers, with the restore's number when more than one waits.

The copies are not encrypted. No backup takes them, and in a Git repository their names go into its private ignore list, `.git/info/exclude`. Keep them in a folder of your own with `--stash-in ~/Old`, or keep none with `--no-stash`. Without a terminal, as in a scheduled job, a restore makes no copies unless you add `--stash`. Which restores wait, with the paths of their copies, is kept in `~/.config/envsurance/checks.json`, which only you can read.

## See how a file changed

```bash
pbpaste | python3 envsurance.py history --from ~/Backups
```

`history` reads your key once, opens this computer's snapshots in memory and lists the files they hold, the one that changed last first. Open one to see two versions side by side, before and after, with the lines that changed marked. Go to older and newer versions, show the values, which are hidden until you ask, and restore either version, which works like any restore in place. Nothing is written to disk until you restore.

`--computer Studio` shows another computer's snapshots, and `--file acme/.env` opens one file. In a pipe it prints instead: the list of files, or with `--file` each version's date and the lines that changed, with the values hidden unless you add `--values`.

## Test it

```bash
bash apps/cli/scripts/gate.sh
```

The tests run the shared cases in [`shared/file-rules`](../../shared/file-rules) and [`shared/history`](../../shared/history), which every version of Envsurance runs, and back up and restore through age when it is on your `PATH`.
