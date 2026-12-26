// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Presets.swift (envsurance)

/// The groups setup offers, and what every set of rules leaves out.
///
/// The lists match the prototype's, and the shared test vectors hold a copy, so a test fails when
/// the two drift apart.
public enum Presets {
    /// The groups setup offers, in the order it shows them.
    public static let all: [Preset] = [
        Preset(id: "env", title: ".env files", patterns: [".env", ".env.*", "*.env"]),
        Preset(
            id: "secrets",
            title: "Local dev secrets",
            patterns: [".dev.vars", ".envrc", ".secrets", "secrets.json", "secrets.yml", "secrets.yaml", "secrets.toml"]
        ),
        Preset(
            id: "keys",
            title: "Keys and certificates",
            patterns: ["*.pem", "*.key", "*.p8", "*.p12", "*.pfx", "*.jks", "*.keystore"]
        ),
        Preset(id: "registries", title: "Package registry logins", patterns: [".npmrc", ".yarnrc.yml", ".pypirc"]),
        Preset(
            id: "cloud",
            title: "Cloud and Firebase credentials",
            patterns: [
                "service-account*.json", "google-services.json", "GoogleService-Info.plist", "credentials.json",
                "*-credentials.json", "client_secret*.json",
            ]
        ),
        Preset(id: "terraform", title: "Terraform variables", patterns: ["*.tfvars"]),
    ]

    /// Never saved: templates, which hold no secrets, and the copies a restore stashes until the user has checked it,
    /// whose contents the backups hold already.
    public static let neverFiles: [String] = ["*.example", "*.sample", "*.template", "*.stashed", "*.stashed-*"]

    /// Folders that never hold anything worth saving: never entered.
    public static let neverFolders: [String] = [
        "node_modules", ".git", ".next", ".nuxt", ".svelte-kit", ".turbo", ".cache", ".venv", "venv", "__pycache__",
        "dist", "build", "out", "vendor", "Pods", "DerivedData", ".gradle", "target", ".terraform", "coverage",
    ]

    /// The largest file a snapshot takes, in bytes. A larger one is left out with a warning.
    public static let maxFileBytes = 1_048_576
}
