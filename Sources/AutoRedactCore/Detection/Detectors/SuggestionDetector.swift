import Foundation

/// Marks what a model proposed on the page (see `DetectionMethod`), after checking each proposal.
///
/// A model answers with text, so every suggestion is looked up in the lines again; what does not
/// stand there is ignored. Models also guess, so the checks are strict:
/// - A name must be a full name. Single-word guesses are too often a product or a town.
/// - An address, bank detail, contact detail or number must contain what such a thing always has
///   (digits, or an @ in an e-mail address).
/// - Amounts, quantities and dates are never redacted on a model's word, whatever it calls them,
///   and neither is anything that overlaps one.
struct SuggestionDetector: SpanDetector {
    let lexicon: Lexicon

    private let wordStart = #"(?<![\p{L}\d])"#
    private let wordEnd = #"(?![\p{L}\d])"#

    func detect(in page: TextPage, hits: PageHits) {
        guard let suggestions = page.suggestions else { return }
        let towns = hits.towns()
        for suggestion in Set(suggestions) {
            if suggestion.category == .name {
                markName(suggestion.text, in: page, hits: hits, towns: towns)
            } else if isPlausible(suggestion) {
                markValue(suggestion, in: page, hits: hits)
            }
        }
    }

    // MARK: Names

    private func markName(_ suggestion: String, in page: TextPage, hits: PageHits, towns: Set<String>) {
        guard let words = nameWords(of: suggestion, towns: towns) else { return }
        let escaped = words.map(NSRegularExpression.escapedPattern(for:))
        let wholeName = "(?i)" + wordStart + escaped.joined(separator: #"[\s.,]+"#) + wordEnd
        var isFound = false
        for (index, line) in page.lines.enumerated() {
            // A model may change the case of a name, but a name in the text always starts with a capital.
            for range in Regex.matches(wholeName, in: line.text) where line.text[range].first?.isUppercase == true {
                hits.add(range, inLine: index, as: .name, isConfirmed: false)
                isFound = true
            }
        }
        // The model writes "Gerhard Brandt" for "Gerhard und Ilse Brandt": the words stand apart on one line.
        guard !isFound, words.count > 1 else { return }
        for (index, line) in page.lines.enumerated() {
            let ranges = escaped.compactMap { Regex.firstMatch("(?i)" + wordStart + $0 + wordEnd, in: line.text) }
            guard ranges.count == words.count else { continue }
            for range in ranges { hits.add(range, inLine: index, as: .name, isConfirmed: false) }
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

    // MARK: Addresses, bank details, contact details and numbers

    private func markValue(_ suggestion: Suggestion, in page: TextPage, hits: PageHits) {
        // The same characters, with any amount of space between the words.
        let words = suggestion.text.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)) }
        let pattern = wordStart + words.joined(separator: #"\s*"#) + wordEnd
        for (index, line) in page.lines.enumerated() {
            let untouchable = Patterns.amountsAndDates(in: line.text)
            for range in Regex.matches(pattern, in: line.text) where !untouchable.contains(where: { $0.overlaps(range) }) {
                hits.add(range, inLine: index, as: suggestion.category, isConfirmed: false)
            }
        }
    }

    private func isPlausible(_ suggestion: Suggestion) -> Bool {
        let text = suggestion.text.trimmingCharacters(in: .whitespaces)
        let digits = text.filter(\.isNumber).count
        // Never an amount, a date, a day and month ("09-01"), a year or a quantity ("47,221").
        guard (4...80).contains(text.count), !Patterns.isAmountOrDate(text), !Regex.isMatch("^(?:\(Patterns.date))$", text),
              !Regex.isMatch(#"^(?:\d{1,2}[-/.]\d{1,2}\.?|(?:19|20)\d{2}|\d{1,3}(?:[.,'’]\d{3})+)$"#, text) else { return false }
        let hasLetters = text.contains { $0.isLetter }
        switch suggestion.category {
        case .address:
            // A street with its number or a postcode with its town: digits and at least one word.
            // And not a number with an ordinary word, such as "125 Tage".
            let words: [Substring] = text.split(whereSeparator: { !$0.isLetter }).filter { $0.count > 1 }
            let isOnlyOrdinaryWords = words.allSatisfy { lexicon.isStopWord($0) }
            return digits >= 1 && !words.isEmpty && !isOnlyOrdinaryWords && text.split(separator: " ").count >= 2
        case .bank:
            return digits >= 6
        case .contact:
            return Regex.isMatch(#"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, text) || (digits >= 6 && !hasLetters)
        case .id:
            // Numbers and codes, never a plain word. Short plain numbers ("1042") are mostly counts,
            // shop numbers or cheque numbers.
            return digits >= (hasLetters ? 3 : 5) && text.split(separator: " ").count <= 6
        case .name, .code, .face, .manual:
            return false
        }
    }
}
