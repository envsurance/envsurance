// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Links.swift (envsurance)
import Foundation

/// The web addresses the app opens in the browser. The app itself never connects to any of them.
public enum Links {
    /// Where the Support button goes: GitHub Sponsors and Stripe, on one page.
    public static let support = checked("https://envsurance.com/support")

    /// The URL of a built-in address. A broken one is a programming error, and a test reads every one.
    static func checked(_ address: String) -> URL {
        guard let url = URL(string: address), url.scheme == "https", url.host() != nil else {
            preconditionFailure("Envsurance has a broken built-in link: \(address)")
        }
        return url
    }
}
