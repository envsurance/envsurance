<!-- SECURITY.md (envsurance) -->
# Security

## Reporting a problem

Please report a security issue privately: open this repo's Security tab and choose Report a vulnerability. Only the maintainers see the report. Please give us the chance to fix the problem before you share details anywhere else.

## Supported versions

There is no release yet. Once there is, the latest release gets every security fix.

## How Envsurance is built to protect your files

- Snapshots are encrypted with [age](https://age-encryption.org) to a post quantum key (ML-KEM-768 with X25519). Envsurance never writes a snapshot encrypted to a classic key, and before it keeps a snapshot it reads the header back and checks that its only recipient is post quantum.
- The app never stores your key where it can be read. Setup holds it in memory while it shows it, and the app keeps only the public half, which can encrypt but cannot decrypt. When you copy the key, the copy is marked so clipboard managers leave it out of their history, and the app clears the clipboard once you paste the key back. The one page policy PDF, which holds the key, is saved only where you choose, readable by you alone.
- A passkey you add seals a copy of your key into a slot, a small file in your backup folder: AES-256-GCM, under a key derived with HKDF-SHA256 from the secret your passkey gives for that slot (the WebAuthn PRF extension). Only that passkey opens the slot, and the app checks that it does before saving it. The 256 bit symmetric seal is not what a quantum computer breaks. A security key keeps its secret on the key; a passkey in iCloud Keychain or another passkey app syncs through that app, and Apple documents no post quantum protection for that sync. Your key still opens every snapshot on its own. [shared/FORMAT.md](shared/FORMAT.md) sets out the slot.
- Your files are packed and compressed in memory and reach age through a pipe. No unencrypted copy is written to disk.
- The app runs in Apple's App Sandbox with the hardened runtime and has no network permission. It reaches only the folders you pick, through bookmarks macOS issues for them. The gate checks the signature of every build for exactly the permissions in [apps/macos/Config/Envsurance.entitlements](apps/macos/Config/Envsurance.entitlements). A release adds only the link to envsurance.com that passkeys need, in [apps/macos/Config/Envsurance-Release.entitlements](apps/macos/Config/Envsurance-Release.entitlements), authorized by the Developer ID provisioning profile it carries, and the release workflow checks the signed app against that file.
- The app carries age and age-keygen, built from age's source release with a pinned Go, both checked by SHA-256, with every dependency taken from that release and no network during the build. The build is reproducible, and [apps/macos/scripts/age-build.sha256](apps/macos/scripts/age-build.sha256) records its result: every build, on a Mac and in CI, has to match it. Each tool is signed with the hardened runtime and [apps/macos/Config/Helper.entitlements](apps/macos/Config/Helper.entitlements), so it runs inside the app's sandbox, and the gate checks both.
- Releases are built only by [the release workflow](.github/workflows/release.yml), on GitHub's runners and from `main`, never on a laptop. The app and its disk image are signed with Niche Nudge LLC's Developer ID and notarized by Apple, and each release lists the SHA-256 of its files in `SHA256SUMS`.
