import Foundation

/// A small, cached wrapper around `NSRegularExpression` that speaks Swift string ranges.
enum Regex {
    private static var cache: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()

    private static func compiled(_ pattern: String) -> NSRegularExpression {
        lock.lock(); defer { lock.unlock() }
        if let regex = cache[pattern] { return regex }
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            preconditionFailure("Invalid detection pattern: \(pattern)")
        }
        cache[pattern] = regex
        return regex
    }

    /// Every match of `pattern` in `text`. `group` selects a capture group; 0 is the whole match.
    static func matches(_ pattern: String, in text: String, group: Int = 0) -> [Range<String.Index>] {
        compiled(pattern).matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range(at: group), in: text)
        }
    }

    static func firstMatch(_ pattern: String, in text: String, group: Int = 0) -> Range<String.Index>? {
        guard let match = compiled(pattern).firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return Range(match.range(at: group), in: text)
    }

    static func isMatch(_ pattern: String, _ text: String) -> Bool {
        firstMatch(pattern, in: text) != nil
    }

    /// A non-capturing group that matches any of the given fragments. An empty list matches nothing.
    static func anyOf(_ fragments: [String]) -> String {
        fragments.isEmpty ? "(?!)" : "(?:" + fragments.joined(separator: "|") + ")"
    }

    /// Plain words as a group, with regex characters escaped.
    static func anyOf(words: [String]) -> String {
        anyOf(words.map(NSRegularExpression.escapedPattern(for:)))
    }
}
