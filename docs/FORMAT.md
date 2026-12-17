<!-- docs/FORMAT.md (envsurance) -->
# Snapshot format

Envsurance writes snapshots that open with standard tools, so your backups never depend on the app. This is the format the first release will write. Until that release it may still change.

## File names

`env-YYYY-MM-DD_HH-MM-SS.tar.gz.age`: the date and time the snapshot was taken, in the Mac's local time. For example, `env-2026-12-17_09-30-00.tar.gz.age`. Envsurance writes a new snapshot only when the contents changed since the last one, and keeps every earlier one.

## Encryption

Each snapshot is an [age](https://age-encryption.org/v1) file encrypted to one post-quantum hybrid key (ML-KEM-768 with X25519), which age supports from version 1.3. The public key starts with `age1pq1`, and the key you keep in your password manager starts with `AGE-SECRET-KEY-PQ-1`. Envsurance never encrypts to a classic key, and age itself refuses to mix the two kinds in one file.

The header of an age file is plain text, so you can check the key type without the key:

```bash
head -n 2 env-2026-12-17_09-30-00.tar.gz.age
```

The second line starts with `-> mlkem768x25519`.

## Contents

Inside the encryption is a tar archive compressed with gzip. Each entry is a regular file, named by its path relative to your home folder, such as `Developer/app/.env`. A file outside your home folder is named `_outside_home/` followed by its full path without the leading slash. Each entry keeps the file's permissions and its modification time.

## Restore by hand

You need age 1.3 or later (`brew install age`) and your key. Copy the key from your password manager, then in Terminal:

```bash
mkdir ~/Restored
age -d -i <(pbpaste) env-2026-12-17_09-30-00.tar.gz.age | tar -xzf - -C ~/Restored
pbcopy < /dev/null
```

`<(pbpaste)` hands the key to age without writing it to a file, and the last line clears your clipboard. Your files appear under `~/Restored` in their folders. Copy back the ones you need.
