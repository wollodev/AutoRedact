/// Decides whether a name candidate really is one.
enum NameCandidate {
    /// Whether a full name could stand in the text: two capitalized words next to each other that are
    /// not ordinary words, as in "Ulrich Längle" or "J. de Vries". Lowercase particles and initials
    /// may stand between them.
    static func mayContainFullName(_ text: String, lexicon: Lexicon) -> Bool {
        var hasNameWordBefore = false
        for piece in text.split(whereSeparator: \.isWhitespace) {
            let word = piece.trimmingCharacters(in: .punctuationCharacters)
            if Regex.isMatch("^\(Patterns.nameWord)$", word), !lexicon.isStopWord(word) {
                if hasNameWordBefore { return true }
                hasNameWordBefore = true
            } else if !Regex.isMatch("^\(Patterns.particleOrInitial)$", word) {
                hasNameWordBefore = false
            }
        }
        return false
    }

    /// Drops ordinary words from both ends ("Frau Kollegin Müller Ihre Abrechnung" keeps "Müller") and rejects
    /// the candidate when no name-like word is left.
    static func cleaned(_ range: Range<String.Index>, in text: String, lexicon: Lexicon) -> Range<String.Index>? {
        var words = text[range].split(separator: " ")
        while let last = words.last, lexicon.isStopWord(last) || lexicon.isNameConnector(last) { words.removeLast() }
        while let first = words.first, lexicon.isStopWord(first) { words.removeFirst() }
        guard let first = words.first, let last = words.last, !words.allSatisfy({ lexicon.isStopWord($0) }) else { return nil }
        return first.startIndex..<last.endIndex
    }
}
