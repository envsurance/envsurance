<!-- shared/FORMAT.md (envsurance) -->
# Snapshot format

Envsurance writes snapshots that open with standard tools, so your backups never depend on the app. This is the format the first release will write, on every platform. Until that release it may still change.

## Where snapshots go

In the folder you pick, Envsurance makes a folder named `Envsurance`, and in it one folder for each Mac, named after the Mac when it was set up:

```
My Drive/Envsurance/Studio/env-2026-12-17_09-30-00.tar.gz.age
```

Two Macs that back up to the same place never mix their snapshots, and a Mac that is renamed later keeps its folder.

## File names

`env-YYYY-MM-DD_HH-MM-SS.tar.gz.age`: the date and time the snapshot was taken, in the Mac's local time. For example, `env-2026-12-17_09-30-00.tar.gz.age`. Envsurance writes a new snapshot only when the contents changed since the last one, and keeps every earlier one. A file that was only touched, or saved unchanged, is no change: a change is a file added or removed, or a different content or permission.

Before a restore puts files back in place, Envsurance saves the versions it is about to replace as a snapshot of their own, named and written the same way, so the restore can be undone by restoring that snapshot. It holds only those files.

## Encryption

Each snapshot is an [age](https://age-encryption.org/v1) file encrypted to one post quantum hybrid key (ML-KEM-768 with X25519), which age supports from version 1.3. The public key starts with `age1pq1`, and the key you keep in your password manager starts with `AGE-SECRET-KEY-PQ-1`. Envsurance never encrypts to a classic key, and age itself refuses to mix the two kinds in one file.

The app carries age and age-keygen, built from age's source release at a pinned version. Before a snapshot gets its name, Envsurance reads the header age wrote and keeps the snapshot only when the header holds exactly one recipient stanza, and that stanza is the post quantum one.

The header of an age file is plain text, so you can check the key type without the key:

```bash
head -n 2 env-2026-12-17_09-30-00.tar.gz.age
```

The second line starts with `-> mlkem768x25519`.

## Contents

Inside the encryption is a tar archive in the POSIX format, compressed with gzip. Each entry is a regular file, named by its path relative to your home folder, such as `Developer/app/.env`. A file outside your home folder is named `_outside_home/` followed by its full path without the leading slash. A name that does not fit a classic tar header, because it is long or not plain ASCII, is carried in a pax header, which every current tar reads. Each entry keeps the file's permissions and its modification time.

The archive is built in memory and goes to age through a pipe, so no unencrypted copy of a snapshot is ever written to disk.

## Restore by hand

You need age 1.3 or later (`brew install age`) and your key. Copy the key from your password manager, then in Terminal:

```bash
mkdir ~/Restored
age -d -i <(pbpaste) env-2026-12-17_09-30-00.tar.gz.age | tar -xzf - -C ~/Restored
pbcopy < /dev/null
```

`<(pbpaste)` hands the key to age without writing it to a file, and the last line clears your clipboard. Your files appear under `~/Restored` in their folders. Copy back the ones you need.
