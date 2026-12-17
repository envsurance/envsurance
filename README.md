<!-- README.md (envsurance) -->
# Envsurance

**Save the envs.**

Envsurance keeps encrypted, dated backups of the .env files and keys on your Mac, so losing your Mac never means losing your local secrets.

> Envsurance is being built in the open and has no release yet. This page describes the app the first release will be. Watch this repo to hear when it's out.

## What it does

- Finds the .env files, keys and other local secrets in the folders you choose. Common kinds are ready to tick, and you can add your own patterns and leave out any project or folder.
- Encrypts a snapshot of them with [age](https://age-encryption.org), using a post-quantum key, and writes it to a folder you pick, such as iCloud Drive or Google Drive, so your sync app carries it off your Mac.
- Takes a new snapshot when your files change, on a schedule, or at a set time, and keeps every earlier one. You can restore the latest or the one from any date.

## What it never does

- It never connects to the internet. The app has no network permission at all, and every build is checked for one. Links you click open in your browser.
- It has no account, no tracking and no analytics.
- It never stores your key. You keep it in your password manager.
- It never locks you in. Every snapshot opens with the open source age tool and tar, without Envsurance.

## Restore without the app

You need age 1.3 or later (`brew install age`) and your key. Copy the key from your password manager, then in Terminal:

```bash
mkdir ~/Restored
age -d -i <(pbpaste) env-2026-12-17_09-30-00.tar.gz.age | tar -xzf - -C ~/Restored
pbcopy < /dev/null
```

The last line clears the key from your clipboard. [docs/FORMAT.md](docs/FORMAT.md) describes the format in full.

## Status

Built so far: the rules that decide which files are saved, the scan that finds them, their tests, and a menu bar app that starts. Next come the setup screens, then backups and restore, then the first signed release.

## Pricing

Envsurance is free for individuals. Companies that use it are expected to pay $25 per developer per year as company support. Nothing in the app checks this: it's an honest ask that keeps the project going. The code is open source under the MIT license either way.

## Support Envsurance

If Envsurance helps you, you'll be able to support it through GitHub Sponsors or Stripe. Both open with the first release.

## Build it yourself

You need a Mac with macOS 15 or later, Xcode, and Python 3.9 or later. The gate fetches XcodeGen on its first run, at the release this repo pins. Then, from this folder:

```bash
bash scripts/gate.sh
```

That runs the tests, builds the app the way CI does, and checks that the app holds no permission it shouldn't. [CONTRIBUTING.md](CONTRIBUTING.md) has the rest.

## Security

Please report a security issue privately, through this repo's Security tab (Report a vulnerability). [SECURITY.md](SECURITY.md) has the details.

## License

MIT, copyright Niche Nudge LLC. See [LICENSE](LICENSE). The Envsurance name and shield mark are not part of that license: see [TRADEMARKS.md](TRADEMARKS.md).

Envsurance is made by [Niche Nudge](https://nichenudge.com).
