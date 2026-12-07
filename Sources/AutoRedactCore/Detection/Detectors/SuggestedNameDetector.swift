import Foundation

/// Marks the names that the system's language model found on the page (see `SystemNameModel`).
///
/// The model answers with text, so each name is looked up in the lines again. Only full names count:
/// its single-word guesses are too often a product or a town ("Musterstrom", "Trenton"). Titles are
/// dropped first, and like every guess these names are not repeated across the document.
struct SuggestedNameDetector: SpanDetector {
    let lexicon: Lexicon

    private let wordStart = #"(?i)(?<![\p{L}\d])"#
    private let wordEnd = #"(?![\p{L}\d])"#

    func detect(in page: TextPage, hits: PageHits) {
        guard let suggestions = page.suggestedNames else { return }
        let towns = hits.towns()

        for suggestion in Set(suggestions) {
            guard let words = nameWords(of: suggestion, towns: towns) else { continue }
            let escaped = words.map(NSRegularExpression.escapedPattern(for:))
            let wholeName = wordStart + escaped.joined(separator: #"[\s.,]+"#) + wordEnd
            var isFound = false
            for (index, line) in page.lines.enumerated() {
                // A model may change the case of a name, but a name in the text always starts with a capital.
                for range in Regex.matches(wholeName, in: line.text) where line.text[range].first?.isUppercase == true {
                    hits.add(range, inLine: index, as: .name, isConfirmed: false)
                    isFound = true
                }
            }
            // The model writes "Gerhard Brandt" for "Gerhard und Ilse Brandt": the words stand apart on one line.
            guard !isFound, words.count > 1 else { continue }
            for (index, line) in page.lines.enumerated() {
                let ranges = escaped.compactMap { Regex.firstMatch(wordStart + $0 + wordEnd, in: line.text) }
                guard ranges.count == words.count else { continue }
                for range in ranges { hits.add(range, inLine: index, as: .name, isConfirmed: false) }
            }
        }
    }

    /// The words of a suggested name without titles around it, or nil when it does not look like a name.
    private func nameWords(of suggestion: String, towns: Set<String>) -> [String]? {
        var words = suggestion.split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ",;:")) }
            .filter { !$0.isEmpty }
        let isTitle = { (word: String) in Regex.isMatch("^\(lexicon.titles)$", word) || lexicon.isStopWord(word) }
        while let first = words.first, isTitle(first) { words.removeFirst() }
        while let last = words.last, isTitle(last) { words.removeLast() }

        let isNameWord = { (word: String) in Regex.isMatch("^\(Patterns.nameWord)$", word) }
        let isJoiningWord = { (word: String) in Regex.isMatch("^\(Patterns.particleOrInitial)$", word) }
        // "Ulrich Längle" or, with an initial, "S Bennett"; never a single word.
        let nameWordCount = words.filter(isNameWord).count
        let isFullName = (2...5).contains(words.count)
            && (nameWordCount >= 2 || (nameWordCount == 1 && words.contains { Regex.isMatch(#"^\p{Lu}\.?$"#, $0) }))
            && words.allSatisfy { isNameWord($0) || isJoiningWord($0) }
            && !words.contains { lexicon.isStopWord($0) || towns.contains($0) }
        return isFullName ? words : nil
    }
}
