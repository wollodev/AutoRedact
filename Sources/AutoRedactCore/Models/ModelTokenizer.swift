import Foundation

/// Splits a line into the pieces the trained model looks at: words, numbers and single punctuation
/// marks. Training and detection use the same splitting, so the model sees at run time what it
/// learned from.
public enum ModelTokenizer {
    /// - The full stop of a short abbreviation stays with it ("Dr.", "M."), because what stands before
    ///   a name says most about it.
    /// - Anything with a digit in it stays whole ("DE89", "7a", "1ESY116").
    /// - A word may contain apostrophes and hyphens ("O'Connor", "Hans-Peter").
    private static let token = #"[\p{L}\p{M}]{1,5}\.(?![\p{L}\d])|[\p{L}\p{M}\d]*\d[\p{L}\p{M}\d]*|[\p{L}\p{M}]+(?:['’\-][\p{L}\p{M}]+)*|[^\s\p{L}\p{M}\d]"#

    public static func tokens(in text: String) -> [Range<String.Index>] {
        Regex.matches(token, in: text)
    }
}
