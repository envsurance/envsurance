<!-- CONTRIBUTING.md (envsurance) -->
# Contributing

Thanks for helping. Envsurance is small on purpose, so please open an issue to talk a change through before you build it.

## Build and test

You need a Mac with macOS 15 or later, Xcode (from the App Store, opened once), and XcodeGen (`brew install xcodegen`). From the repo:

```bash
bash scripts/gate.sh
```

The gate checks that the shared test vectors are current, runs the tests of `Packages/EnvsuranceCore`, generates the Xcode project from `project.yml`, builds the app for Apple silicon and Intel with warnings as errors, and checks the built app's permissions. CI runs the same gate on every pull request.

To work in Xcode, run `xcodegen generate` and open `Envsurance.xcodeproj`. The project is generated, so settings change in `project.yml`.

## What every change keeps

- No network. The app never connects to anything, and a pull request that adds a network permission or a network call will be closed.
- Post-quantum encryption only.
- Logic lives in `Packages/EnvsuranceCore`, with tests. A fix comes with a test that fails without it.
- No new dependency without a reason, and none that sends data anywhere.
- The file rules match the reference in `scripts/make-vectors.py`. When they change, change both, then run `python3 scripts/make-vectors.py`.

## License of contributions

Contributions are accepted under the MIT license of this repo. You keep the copyright of what you write.
