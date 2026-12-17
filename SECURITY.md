<!-- SECURITY.md (envsurance) -->
# Security

## Reporting a problem

Please report a security issue privately: open this repo's Security tab and choose Report a vulnerability. Only the maintainers see the report. Please give us the chance to fix the problem before you share details anywhere else.

## Supported versions

There is no release yet. Once there is, the latest release gets every security fix.

## How Envsurance is built to protect your files

- Snapshots are encrypted with [age](https://age-encryption.org) to a post-quantum key (ML-KEM-768 with X25519). Envsurance never writes a snapshot encrypted to a classic key.
- The app never stores your key. It keeps only the public half, which can encrypt but cannot decrypt.
- Your files are packed and encrypted in memory. No plain copy is written to disk.
- The app runs in Apple's App Sandbox with the hardened runtime and has no network permission. The gate checks the signature of every build for exactly the permissions in [Config/Envsurance.entitlements](Config/Envsurance.entitlements).
- Releases will be signed with a Developer ID, notarized by Apple, and published with their SHA-256.
