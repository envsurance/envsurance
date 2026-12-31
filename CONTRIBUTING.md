<!-- CONTRIBUTING.md (envsurance) -->
# Contributing

Thanks for helping. Envsurance is small on purpose, so please open an issue to talk a change through before you build it.

## How the repo is laid out

- `apps/macos`: the Mac app. `App` is the app itself, kept thin, with its icon in `AppIcon.icon`, an Icon Composer file. `Packages/EnvsuranceCore` holds the logic with its tests. `Config` holds the entitlements of the app and of the tools it carries: one file for the builds anyone makes, and one each for a release and for a maintainer's test copy, which add the link to envsurance.com that passkeys need. `scripts` holds the gate and what it runs.
- `apps/cli`: the command line version, `envsurance.py`, with its tests and its gate in `scripts/gate.sh`.
- `shared`: what every version uses. `FORMAT.md` is the snapshot format. `file-rules` holds the reference implementation of the file rules and `history` the one of stashed copies and a file's history, each with the test cases every version runs.

## Build and test

You need a Mac with macOS 15 or later, Xcode (from the App Store, opened once), and Python 3.9 or later. The gate fetches XcodeGen and Go itself, at the releases the repo pins, so there's nothing else to install. From the root of the repo:

```bash
bash apps/macos/scripts/gate.sh
```

The gate checks that the shared test vectors are current, tests the scripts that ask Apple's servers during a release, builds age and age-keygen from age's source and checks them against `apps/macos/scripts/age-build.sha256`, runs the tests of `EnvsuranceCore`, generates the Xcode project from `project.yml`, builds the app for Apple silicon and Intel with warnings as errors, and checks the permissions of the built app and of the tools it carries. It writes a log of the run, with how long each step took, to `apps/macos/.build/gate/last-run.log`.

Every pull request gets two checks:

- "typecheck, lint, test" runs on Linux in about a minute: the command line version's gate, and all of the Mac app that can be checked without a Mac. A pull request can merge once it is green, and it is merged as one squashed commit.
- "Mac app gate" runs the gate above on one of GitHub's Macs, then checks the built app's icon and runs the command line version's gate there. It doesn't block a merge, because GitHub can be short of Macs. So run the gate on your own Mac before you open a pull request that touches the app.

A release passes the whole gate once more before it is signed. The workflow "macOS 15", which a maintainer starts by hand, runs the gate on the oldest macOS the app supports, or opens the signed app there and takes pictures of what it shows.

Two things need a signature that a build of your own doesn't have, and in it the app says so where they are. Passkeys need the team's identity and a provisioning profile; maintainers test them with `apps/macos/scripts/install-test-copy.sh`. And only a release can switch on opening at login: macOS ties that entry to the signature of the copy that made it, so one made by your build would keep a release you install later from changing it. If a build from before 29 December 2026 made such an entry on your Mac, a release says "Set in System Settings" there. `sudo sfltool resetbtm` in Terminal and a restart clear it, together with the login and background items of every other app. Everything else works.

The command line version's gate is `bash apps/cli/scripts/gate.sh`. It needs Python 3.9 or later, and age 1.3 or later on your `PATH` for the tests that back up and restore for real; without age they are skipped, and CI runs them.

The first run of the Mac app's gate downloads Go and age's source and builds age, which takes a minute or two. Later runs reuse what it built. Xcode builds into your Caches folder, which `apps/macos/.build/gate/xcode` links to, so the gate also works in a repo that sits in a folder iCloud syncs, such as Documents. If you change the pins in `scripts/build-age.sh`, delete `scripts/age-build.sha256`: the next run puts age through its own tests, which takes a few minutes, then records the new build, and you commit that file with your change.

To work in Xcode, run the gate once, which builds the age tools and generates `apps/macos/Envsurance.xcodeproj`, then open it. After a change to `project.yml`, run the gate again or `.build/tools/xcodegen/bin/xcodegen generate` from `apps/macos`. The project is generated, so settings change in `project.yml`.

## What every change keeps

- No network. The app never connects to anything, and a pull request that adds a network permission or a network call will be closed.
- Post quantum encryption only.
- Logic lives in `Packages/EnvsuranceCore`, with tests. A fix comes with a test that fails without it.
- No new dependency without a reason, and none that sends data anywhere.
- The file rules match the reference in `shared/file-rules/make-vectors.py`, and stashed copies and histories the one in `shared/history/make-vectors.py`, in the Mac app and in the command line version. When one changes, change all three, then run its `make-vectors.py`.

## License of contributions

Contributions are accepted under the MIT license of this repo. You keep the copyright of what you write.
