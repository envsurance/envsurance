<!-- README.md (envsurance) -->
# Envsurance

**Save the envs.**

Envsurance keeps encrypted, dated backups of the .env files and keys on your Mac, so losing your Mac never means losing your local secrets.

[Download for Mac](https://github.com/envsurance/envsurance/releases/latest) or [install with Homebrew](#install). It's free, for macOS 15 or later, with [a command line version](#install) for Linux and servers.

<a href="https://envsurance.com/#film"><img src=".github/media/film.png" width="830" alt="Save the envs, the film: a plant grows an app above the ground, and below it a shield keeps the seed. Press to watch it on envsurance.com, 65 seconds, with sound."></a>

Building your first app, maybe with AI? [What is a .env file?](https://envsurance.com/help/getting-started/what-is-a-env-file) says what the file holds, how to find yours, and why GitHub has no copy of it.

## See it work

Three animations, drawn from the app's own screens with made up projects.

**It works by itself.** Change a file, and about a minute later there's a copy. A new file in the project gets one too.

<img src=".github/media/it-works-by-itself.gif" width="640" alt="A key is added to .env.local in an editor. The menu says Backed up now. A new file, .env.production, appears, and a notification says it was backed up too.">

**Put it back.** Pick the backup from when it worked, put back only what changed, run your app, then say whether it was the right version.

<img src=".github/media/put-it-back.gif" width="640" alt="In Backups, the backup of the evening before is opened with the key. Two changed files are ticked and put back, and Envsurance asks whether these are the versions you wanted.">

**See what changed.** Turn through a file's versions like the pages of a book, with every value hidden.

<img src=".github/media/see-what-changed.gif" width="640" alt="The history of .env.local as an open book, before on the left and after on the right. The pages turn back until the change that removed a key, and Restore This Version puts it back.">

More of them, with the words for what each shows, are on [envsurance.com](https://envsurance.com) and in its [Help Center](https://envsurance.com/help).

## What it does

- Finds the .env files, keys and other local secrets in the folders you choose. Common kinds are ready to tick, and you can add your own patterns and leave out any project, folder or file.
- Encrypts a snapshot of them with [age](https://age-encryption.org), using a post quantum key, and writes it to a folder you pick, such as iCloud Drive or Google Drive, so your sync app carries it off your Mac.
- Takes a new snapshot when your files change, on a schedule, or at a set time, and keeps every earlier one. A new file in a project it already backs up goes into the next snapshot; a new project waits until you include it or leave it out.
- Restores from any snapshot, in Backups: put files back where they were, or copy them into a new folder to compare. Before it replaces anything it saves the current versions, encrypted, so you can undo, and stashes a plain copy of each, such as `.env.stashed`, so you can run your project first. Then it asks whether the restore was right: yes deletes the copies, no puts the old files back. A new Mac can start from your backups during setup.
- Shows how each file changed. Open your backups with your key once, and turn through a file's versions like the pages of a book, before and after side by side, with the changed lines marked and every value hidden until you ask to see it. Look for a variable or a value, and the pages show its lines and turn only through the changes that touched it. Any version can go back from there.
- Opens your backups with a passkey too, if you add one: Touch ID or your Mac's password for a passkey in iCloud Keychain, or a security key from macOS 26.4. The passkey seals a copy of your key in your backup folder, and only that passkey opens it.
- Resets your key when you ask. It makes a new one, and every backup from then on opens with that one only. The earlier backups stay as they are and open with the key they were saved with. Each key can have a passkey of its own.
- Comes as a command line script too, for Linux machines, servers and scheduled jobs, writing and reading the same snapshots.

## What it never does

- It never connects to the internet. The app has no network permission at all, and every build is checked for one. Links you click open in your browser. Passkeys don't change that: macOS itself checks the app's link to envsurance.com.
- It has no account, no tracking and no analytics.
- It never stores your key where it can be read. You keep it in your password manager. A passkey you add keeps a sealed copy that only that passkey opens.
- It never leaves a plain copy behind without telling you. The copies a restore stashes wait for your answer, stay out of every backup and out of Git, and you can switch them off.
- It never locks you in. Every snapshot opens with the open source age tool and tar, without Envsurance.

## Restore without the app

You need age 1.3 or later (`brew install age`) and your key. Copy the key from your password manager, then in Terminal:

```bash
mkdir ~/Restored
age -d -i <(pbpaste) env-2026-12-17_09-30-00.tar.gz.age | tar -xzf - -C ~/Restored
pbcopy < /dev/null
```

The last line clears the key from your clipboard. [shared/FORMAT.md](shared/FORMAT.md) describes the format in full, and [envsurance.com/help](https://envsurance.com/help) walks through every way to restore.

## Install

The [latest release](https://github.com/envsurance/envsurance/releases/latest) has the Mac app and the command line version. There are two ways to install each.

The Mac app, for macOS 15 or later: download the disk image, the file that ends in `.dmg`, open it and drag Envsurance into Applications. Or use Homebrew:

```bash
brew install envsurance/tap/envsurance
```

The first time, Homebrew asks whether to trust Envsurance, as it does for everything that isn't its own. Press `y` to go on.

The command line version, on a Mac or on Linux: download `envsurance.py` from the same release, or use Homebrew, which brings age and Python with it:

```bash
brew install envsurance/tap/envsurance-cli
```

Every release lists the SHA-256 of its files in `SHA256SUMS`. The app is signed by Niche Nudge LLC and notarized by Apple, and every release is built by this repo's [release workflow](.github/workflows/release.yml), never on a laptop.

## Status

Envsurance is a public beta. Everything on this page is built: setup, with your key and its one page policy; backups that run by themselves in three timing modes and catch up after sleep; new files and projects, with notifications; restores in place or to a new folder, with a check afterwards; the history of each file; passkeys; and the command line version, with the same restore check and history. The help articles are at [envsurance.com/help](https://envsurance.com/help). Tell us what breaks or what is missing in [Issues](https://github.com/envsurance/envsurance/issues/new/choose), or with the Feedback button on [envsurance.com](https://envsurance.com).

## Pricing

Envsurance is free for individuals. Companies that use it are expected to pay $25 per developer per year as company support. Nothing in the app checks this: it's an honest ask that keeps the project going. The code is open source under the MIT license either way.

## Support Envsurance

If Envsurance helps you or your company, you can support it:

- **Company support:** $25 per developer per year, with the number of developers set at checkout. [Pay with Stripe](https://buy.stripe.com/fZu14fcBSb2s35j9BUeQM01).
- **Pay what you want:** [pay with Stripe](https://buy.stripe.com/6oUaEP9pGfiI35j4hAeQM00).
- **GitHub Sponsors:** [sponsor Envsurance](https://github.com/sponsors/envsurance).

Payments go to Niche Nudge LLC, which makes Envsurance.

## How the repo is laid out

- [`apps/macos`](apps/macos): the Mac app.
- [`apps/cli`](apps/cli): the command line version, one Python script.
- [`shared`](shared): what every version uses: the snapshot format, the rules that decide which files are backed up, and how a file's history is shown, with the cases every version tests against.

## Build it yourself

You need a Mac with macOS 15 or later, Xcode, and Python 3.9 or later. On its first run the gate fetches XcodeGen and Go at the releases this repo pins, checks each by its SHA-256, and builds age from its source. Then, from the root of the repo:

```bash
bash apps/macos/scripts/gate.sh
```

That runs the tests, builds the app the way CI does, and checks that the app and the tools it carries hold no permission they shouldn't. The command line version has a gate of its own, which needs Python 3.9 or later and, for its end to end tests, age 1.3 or later:

```bash
bash apps/cli/scripts/gate.sh
```

[CONTRIBUTING.md](CONTRIBUTING.md) has the rest.

## Security

Please report a security issue privately, through this repo's Security tab (Report a vulnerability). [SECURITY.md](SECURITY.md) has the details.

## License

MIT, copyright Niche Nudge LLC. See [LICENSE](LICENSE). The Envsurance name and shield mark are not part of that license: see [TRADEMARKS.md](TRADEMARKS.md).

Envsurance is made by [Niche Nudge](https://nichenudge.com).
