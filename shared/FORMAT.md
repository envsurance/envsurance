<!-- shared/FORMAT.md (envsurance) -->
# Snapshot format

Envsurance writes snapshots that open with standard tools, so your backups never depend on the app. This is the format from release 0.9.0 on, on every platform.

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

A plain copy that a restore stashed, named like `.env.stashed` or `.env.stashed-2`, never goes into a snapshot, and neither does a template such as `.env.example`.

The archive is built in memory and goes to age through a pipe, so no unencrypted copy of a snapshot is ever written to disk.

## Restore by hand

You need age 1.3 or later (`brew install age`) and your key. Copy the key from your password manager, then in Terminal:

```bash
mkdir ~/Restored
age -d -i <(pbpaste) env-2026-12-17_09-30-00.tar.gz.age | tar -xzf - -C ~/Restored
pbcopy < /dev/null
```

`<(pbpaste)` hands the key to age without writing it to a file, and the last line clears your clipboard. Your files appear under `~/Restored` in their folders. Copy back the ones you need.

## Passkey slots

A passkey you add in the app opens your backups too. For each one, Envsurance writes a slot: a small JSON file in the `Passkeys` folder beside the Macs' folders, so it travels with the snapshots and a new Mac finds it there.

```
My Drive/Envsurance/Passkeys/passkey-5dfbabeedf318bf3.json
```

The file is named `passkey-` followed by the first 16 hex digits of the SHA-256 of the passkey's credential id. A slot holds your key sealed, so a copy of this folder opens nothing without the passkey, and your key still opens every snapshot on its own. The command line version leaves the folder alone. A slot looks like this, with the long values cut short here:

```json
{
  "added" : "2026-12-20T15:00:00Z",
  "authenticator" : "passkey",
  "credential_id" : "AQIDBAUGBwgJCgsMDQ4PEA==",
  "format" : "envsurance-key-slot",
  "name" : "Envsurance key D0F6 9427",
  "nonce" : "QEFCQ0RFRkdISUpL",
  "recipient" : "age1pq1…",
  "relying_party" : "envsurance.com",
  "salt" : "ICEiIyQlJicoKSorLC0uLzAxMjM0NTY3ODk6Ozw9Pj8=",
  "sealed" : "Yp116d2k…",
  "version" : 1
}
```

- `format` is always `envsurance-key-slot`, and `version` is 1. A later version of Envsurance may write a higher one, which this version leaves alone.
- `relying_party` is `envsurance.com`, the domain every Envsurance passkey belongs to.
- `credential_id` is the passkey's credential id, in base64, which signing in asks for.
- `authenticator` is `passkey` for a passkey kept by iCloud Keychain or another passkey app, which syncs it, or `security-key` for a hardware security key, which keeps its secret.
- `name` is the name the passkey was made with, which your passkey app shows: `Envsurance key` and the start of the SHA-256 of the public key, so the passkeys of two keys are told apart.
- `added` is when the slot was made.
- `recipient` is the public half of the key the slot holds, `age1pq1…`.
- `salt` is 32 random bytes, in base64: what the passkey's PRF extension is asked for. Every slot has its own.
- `nonce` is 12 random bytes and `sealed` is the encrypted key followed by its 16 byte tag, both in base64.

The key is sealed with AES-256-GCM:

1. Signing in with the passkey for the relying party `envsurance.com` asks the WebAuthn PRF extension for `salt`, and the passkey gives a 32 byte secret.
2. The sealing key is HKDF with SHA-256 over that secret, with `salt` as HKDF's salt, and as its info the bytes of `envsurance key slot v1` followed by the credential id's bytes. It is 32 bytes long.
3. The additional data is these seven values, one to a line, joined by a newline (byte 10) with none at the end: `envsurance-key-slot`, the version, `envsurance.com`, the credential id in base64, the authenticator, the salt in base64, the recipient. A slot whose values were changed does not open.
4. `sealed` is AES-256-GCM over your key, the UTF-8 text `AGE-SECRET-KEY-PQ-1…`, with that key, `nonce` and that additional data.

Before saving a slot, the app signs in with the new passkey once more and opens the slot with the secret it gives, so a slot that would not open is never saved.
