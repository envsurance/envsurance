// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Stash/StashName.swift (envsurance)
import Foundation

/// The name of a stashed copy: the file's own name with `.stashed` after it, so `.env.stashed` sits right under
/// `.env` in any list. When that name is taken, by the copy of a restore the user has not checked yet, a number
/// follows it: `.env.stashed-2`. shared/history holds the cases every version of Envsurance names the same way.
enum StashName {
    static let suffix = ".stashed"
    /// How many copies of one file can wait at once.
    static let mostCopies = 99

    /// The name of copy `number` of the file named `name`, counted from 1.
    static func make(for name: String, number: Int = 1) -> String {
        number == 1 ? name + suffix : "\(name)\(suffix)-\(number)"
    }

    /// The name of the file that a copy with this name was made of, or nil when it is no copy's name.
    static func original(of name: String) -> String? {
        guard let found = name.range(of: suffix, options: .backwards), found.lowerBound > name.startIndex else {
            return nil
        }
        let rest = name[found.upperBound...]
        guard rest.isEmpty || isNumber(rest) else {
            return nil
        }
        return String(name[..<found.lowerBound])
    }

    /// Whether `text` is a dash and digits.
    private static func isNumber(_ text: Substring) -> Bool {
        text.first == "-" && text.count > 1 && text.dropFirst().allSatisfy { $0.isASCII && $0.isNumber }
    }
}
