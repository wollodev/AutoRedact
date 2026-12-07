/// Decides whether a name candidate really is one.
enum NameCandidate {
    /// Drops ordinary words from the end ("Frau Müller Ihre Abrechnung" keeps "Müller") and rejects
    /// the candidate when no name-like word is left.
    static func cleaned(_ range: Range<String.Index>, in text: String, lexicon: Lexicon) -> Range<String.Index>? {
        var words = text[range].split(separator: " ")
        while let last = words.last, lexicon.isStopWord(last) || lexicon.isNameConnector(last) { words.removeLast() }
        guard let first = words.first, let last = words.last, !words.allSatisfy({ lexicon.isStopWord($0) }) else { return nil }
        return first.startIndex..<last.endIndex
    }
}
