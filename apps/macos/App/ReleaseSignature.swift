// apps/macos/App/ReleaseSignature.swift (envsurance)
import Security

/// Whether this copy of Envsurance is a release: signed with a Developer ID, which stays the same from one release to
/// the next. The gate's build is signed ad hoc, anew each time, and a maintainer's test copy for development.
enum ReleaseSignature {
    /// What tells a release's signature, in Apple's code requirement language: a certificate from Apple with the mark
    /// of a Developer ID. `scripts/sign-release.sh` reads this line, and holds every release to it before it goes out.
    private static let requirement = "anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists"

    /// Whether this copy is a release. An answer that isn't clear counts as yes, since every copy a user downloads is
    /// one: only a signature that reads well and lacks the mark says no.
    static let isPresent: Bool = {
        var running: SecCode?
        var parsed: SecRequirement?
        guard SecCodeCopySelf([], &running) == errSecSuccess, let code = running,
              SecRequirementCreateWithString(requirement as CFString, [], &parsed) == errSecSuccess, let mark = parsed
        else {
            return true
        }
        return SecCodeCheckValidity(code, [], mark) != errSecCSReqFailed
    }()
}
