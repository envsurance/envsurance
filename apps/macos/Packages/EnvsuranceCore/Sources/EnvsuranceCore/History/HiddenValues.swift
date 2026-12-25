// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/History/HiddenValues.swift (envsurance)

/// Hides the values in a line of a file until the user asks to see them, and leaves what says what the line is about:
/// the name before a value, comments, brackets and the first and last line of a key. The dots are always the same, so
/// they don't give away how long a value is. shared/history holds the cases every version of Envsurance hides the
/// same way.
public enum HiddenValues {
    /// What stands in for a value.
    public static let dots = "\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}"
    /// The longest a name before `=` or `:` may be. Anything longer is text, not a name.
    private static let longestName = 100
    /// A word of a comment this long or longer is taken for a key.
    private static let secretWord = 16
    /// What only opens a block, or holds nothing: there is no value in it to hide.
    private static let openings: Set<String> = [
        "", "{", "[", "|", ">", "|-", ">-", "{}", "[]", "{},", "[],",
    ]

    /// `line` with its value hidden.
    public static func hide(_ line: String) -> String {
        let lead = String(line.prefix(while: isBlank))
        let bare = trimmed(line)
        guard !bare.isEmpty, !bare.allSatisfy({ "{}[](),;".contains($0) }), !isKeyBoundary(bare) else {
            return line
        }
        if let tagged = hideTagged(bare) {
            return lead + tagged
        }
        let marker = ["//", "#", ";"].first { bare.hasPrefix($0) } ?? ""
        let rest = bare.dropFirst(marker.count)
        if let cut = rest.firstIndex(where: { $0 == "=" || $0 == ":" }), cut > rest.startIndex,
           isName(rest[..<cut]), !isPadded(trimmed(rest)) {
            return lead + marker + String(rest[...cut]) + hideValue(rest[rest.index(after: cut)...])
        }
        guard !marker.isEmpty else {
            return lead + dots
        }
        return lead + marker + hideWords(rest)
    }

    /// The text after a name, hidden, with its leading spaces and a comma after it kept.
    private static func hideValue(_ value: Substring) -> String {
        let bare = trimmed(value)
        guard !openings.contains(bare) else {
            return String(value)
        }
        return String(value.prefix(while: isBlank)) + dots + (bare.hasSuffix(",") ? "," : "")
    }

    /// A comment with every word that could be a key hidden.
    private static func hideWords(_ text: Substring) -> String {
        var hidden = ""
        var word = ""
        for character in text + " " {
            guard isBlank(character) else {
                word.append(character)
                continue
            }
            hidden += word.unicodeScalars.count >= secretWord ? dots : word
            hidden.append(character)
            word = ""
        }
        return String(hidden.dropLast())
    }

    /// A line of a property list or another XML file: the name in `<key>` stays, the text in any other element is
    /// hidden, and a lone tag stays. Nil when the line is something else.
    private static func hideTagged(_ bare: String) -> String? {
        guard bare.hasPrefix("<"), bare.hasSuffix(">"), let opened = bare.firstIndex(of: ">") else {
            return nil
        }
        let first = bare[bare.index(after: bare.startIndex)..<opened]
        if opened == bare.index(before: bare.endIndex) {
            var name = first.hasPrefix("/") ? first.dropFirst() : first
            name = name.hasSuffix("/") ? name.dropLast() : name
            return isTagName(name) ? bare : nil
        }
        let after = bare.index(after: opened)
        guard isTagName(first), let closing = bare[after...].range(of: "</", options: .backwards) else {
            return nil
        }
        let last = bare[closing.upperBound...].dropLast()
        guard isTagName(last) else {
            return nil
        }
        if first == "key" || closing.lowerBound == after {
            return bare
        }
        return "<\(first)>\(dots)</\(last)>"
    }

    private static func isTagName(_ text: Substring) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isASCII && $0.isLetter }
    }

    /// Whether `bare` is the first or last line of a key, such as `-----BEGIN PRIVATE KEY-----`.
    private static func isKeyBoundary(_ bare: String) -> Bool {
        for start in ["-----BEGIN ", "-----END "] where bare.hasPrefix(start) && bare.hasSuffix("-----") {
            let name = bare.dropFirst(start.count).dropLast(5)
            return !name.isEmpty && name.allSatisfy {
                $0 == " " || ($0.isASCII && ($0.isUppercase || $0.isNumber))
            }
        }
        return false
    }

    /// Whether `text` can be the name before a value: short, with a letter or digit, and nothing a value would hold.
    private static func isName(_ text: Substring) -> Bool {
        text.unicodeScalars.count <= longestName
            && text.contains { isLetterOrDigit($0) }
            && text.allSatisfy { isLetterOrDigit($0) || "_-.$/@[]\"' \t".contains($0) }
    }

    /// Whether `text` is a key written in base64 or base32, whose padding would otherwise read as an empty value: `=`
    /// signs alone after the first one, or one `=` after 16 characters or more in both upper and lower case.
    private static func isPadded(_ text: String) -> Bool {
        var body = Substring(text)
        while body.last == "=" {
            body.removeLast()
        }
        guard !body.isEmpty, body.allSatisfy({ isLetterOrDigit($0) || "+/_-".contains($0) }) else {
            return false
        }
        let signs = text.count - body.count
        let isMixed = body.contains(where: \.isUppercase) && body.contains(where: \.isLowercase)
        return signs > 1 || (signs == 1 && body.count >= secretWord && isMixed)
    }

    private static func isLetterOrDigit(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber)
    }

    private static func isBlank(_ character: Character) -> Bool {
        character == " " || character == "\t"
    }

    /// `text` without the spaces and tabs around it.
    private static func trimmed(_ text: some StringProtocol) -> String {
        var bare = text.drop(while: isBlank)
        while let last = bare.last, isBlank(last) {
            bare = bare.dropLast()
        }
        return String(bare)
    }
}
