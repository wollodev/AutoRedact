import Foundation

/// Marks what a model proposed on the page (see `DetectionMethod`), after checking each proposal.
///
/// A model answers with text, so every suggestion is looked up in the lines again; what does not
/// stand there is ignored. Models also guess, so the checks are strict:
/// - A name must be a full name. Single-word guesses are too often a product or a town.
/// - An address, bank detail, contact detail or number must contain what such a thing always has
///   (digits, or an @ in an e-mail address) and must not be made of plain words.
/// - Dates, times, amounts and quantities are never redacted on a model's word, whatever it calls
///   them. Where a suggestion contains one, only what stands beside it is looked at, and nothing
///   is marked that reaches into one on the page.
struct SuggestionDetector: SpanDetector {
    let lexicon: Lexicon

    private let wordStart = #"(?<![\p{L}\d])"#
    private let wordEnd = #"(?![\p{L}\d])"#

    func detect(in page: TextPage, hits: PageHits) {
        guard let suggestions = page.suggestions else { return }
        let towns = hits.towns()
        let untouchable = page.lines.map { lexicon.datesAndAmounts(in: $0.text) }
        for suggestion in Set(suggestions) {
            if suggestion.category == .name {
                markName(suggestion.text, in: page, hits: hits, towns: towns, untouchable: untouchable)
            } else if suggestion.category == .contact, Regex.isMatch(emailAddress, suggestion.text.trimmingCharacters(in: .whitespaces)) {
                // An e-mail address is unmistakable, and digits in it are no amount.
                markValue(suggestion, in: page, hits: hits, untouchable: [])
            } else {
                for part in parts(of: suggestion) {
                    // A model is often right that something is personal and wrong about what it is: a policy
                    // number it calls an address is still a number.
                    if isPlausible(part) {
                        markValue(part, in: page, hits: hits, untouchable: untouchable)
                    } else if part.category != .id {
                        for number in parts(of: Suggestion(part.text, .id)) where isPlausible(number) {
                            markValue(number, in: page, hits: hits, untouchable: untouchable)
                        }
                    }
                }
            }
        }
    }

    // MARK: Names

    private func markName(_ suggestion: String, in page: TextPage, hits: PageHits, towns: Set<String>, untouchable: [[Range<String.Index>]]) {
        guard let words = nameWords(of: suggestion, towns: towns) else { return }
        // Some months are names too ("Jan", "August"), so only a month with its year counts as a date here:
        // "Dez. 2025" is never part of a name, the "Jan" in "20 Jan Müller" may be.
        func isInDate(_ range: Range<String.Index>, line: Int) -> Bool {
            untouchable[line].contains { $0.overlaps(range) && Regex.isMatch(#"\d{4}"#, String(page.lines[line].text[$0])) }
        }
        let escaped = words.map(NSRegularExpression.escapedPattern(for:))
        let wholeName = "(?i)" + wordStart + escaped.joined(separator: #"[\s.,]+"#) + wordEnd
        var isFound = false
        for (index, line) in page.lines.enumerated() {
            // A model may change the case of a name, but a name in the text always starts with a capital.
            for range in Regex.matches(wholeName, in: line.text) where line.text[range].first?.isUppercase == true && !isInDate(range, line: index) {
                hits.add(range, inLine: index, as: .name, isConfirmed: false)
                isFound = true
            }
        }
        // The model writes "Gerhard Brandt" for "Gerhard und Ilse Brandt": the words stand apart on one line.
        guard !isFound, words.count > 1 else { return }
        for (index, line) in page.lines.enumerated() {
            let ranges = escaped.compactMap { Regex.firstMatch("(?i)" + wordStart + $0 + wordEnd, in: line.text) }
            guard ranges.count == words.count, !ranges.contains(where: { isInDate($0, line: index) }) else { continue }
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

    private let emailAddress = #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#
    /// A word that is part of a number or code: it has a digit, or is a short code in capitals ("VK", "MWST").
    private let codeWord = #"^(?:.*\d.*|\p{Lu}{1,4})$"#

    /// What is left of a suggestion when the dates and amounts in it are cut out, piece by piece and
    /// without the plain words at the edges: "Leeds LS2 9DR from March 2022" leaves "Leeds LS2 9DR",
    /// "Kundennummer 4471882 vom 14.01.2026" leaves "4471882". A date or an amount alone leaves nothing.
    private func parts(of suggestion: Suggestion) -> [Suggestion] {
        let text = suggestion.text
        var pieces: [(text: String, isCut: Bool)] = []
        var cursor = text.startIndex
        let dates = lexicon.datesAndAmounts(in: text).sorted { $0.lowerBound < $1.lowerBound }
        for range in dates where range.upperBound > cursor {
            if range.lowerBound > cursor { pieces.append((String(text[cursor..<range.lowerBound]), true)) }
            cursor = range.upperBound
        }
        pieces.append((String(text[cursor...]), !dates.isEmpty))
        // A sender line holds several things: "Malerbetrieb Sonnleitner · Gewerbering 14 · 93047 Regensburg".
        // Each one is looked at on its own, so the company is not redacted along with its address.
        if suggestion.category == .address {
            pieces = pieces.flatMap { piece -> [(text: String, isCut: Bool)] in
                var start = piece.text.startIndex
                var parts: [(text: String, isCut: Bool)] = []
                for separator in Regex.matches(#"\s[·•|\-–—]\s"#, in: piece.text) {
                    parts.append((String(piece.text[start..<separator.lowerBound]), piece.isCut))
                    start = separator.upperBound
                }
                return parts + [(String(piece.text[start...]), piece.isCut)]
            }
        }

        return pieces.compactMap { piece -> Suggestion? in
            var words = piece.text.split(whereSeparator: \.isWhitespace).map(String.init)
            // An address keeps its words ("Am Hang 3"), except small ones left over next to a date
            // ("from", "seit"). Everything else is a number or code, with no plain word or label ("IBAN", "CIF") at its edges.
            let isLoose = { (word: String) -> Bool in
                let word = word.trimmingCharacters(in: .punctuationCharacters)
                return suggestion.category == .address
                    ? word.isEmpty || (piece.isCut && !word.contains(where: \.isNumber) && word == word.lowercased())
                    : !Regex.isMatch(self.codeWord, word) || self.lexicon.isStopWord(word) || self.lexicon.startsWithNumberLabel(word)
            }
            while let last = words.last, isLoose(last) { words.removeLast() }
            while let first = words.first, isLoose(first) { words.removeFirst() }
            // No punctuation of the sentence around it, and no bracket that was opened or closed elsewhere.
            var text = words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ",;:|·–—-/"))
            if text.hasSuffix(")"), !text.contains("(") { text.removeLast() }
            if text.hasPrefix("("), !text.contains(")") { text.removeFirst() }
            return text.isEmpty ? nil : Suggestion(text, suggestion.category)
        }
    }

    private func markValue(_ suggestion: Suggestion, in page: TextPage, hits: PageHits, untouchable: [[Range<String.Index>]]) {
        // The same characters, with any amount of space between the words.
        let words = suggestion.text.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)) }
        let pattern = wordStart + words.joined(separator: #"\s*"#) + wordEnd
        for (index, line) in page.lines.enumerated() {
            let untouchable = index < untouchable.count ? untouchable[index] : []
            for match in Regex.matches(pattern, in: line.text) {
                let range = suggestion.category == .address ? match : wholeCode(around: match, in: line.text)
                guard !untouchable.contains(where: { $0.overlaps(range) }) else { continue }
                hits.add(range, inLine: index, as: suggestion.category, isConfirmed: false)
            }
        }
    }

    /// A model sometimes names only a part of a number or code: "7741-2290" of "TO-7741-2290". The
    /// rest belongs to it: what is joined by a hyphen or slash, or by a full stop between digits.
    private func wholeCode(around range: Range<String.Index>, in text: String) -> Range<String.Index> {
        let characters = Array(text)
        var lower = text.distance(from: text.startIndex, to: range.lowerBound)
        var upper = text.distance(from: text.startIndex, to: range.upperBound)
        func isCodeCharacter(_ index: Int) -> Bool { characters.indices.contains(index) && (characters[index].isLetter || characters[index].isNumber) }
        func isJoint(_ index: Int) -> Bool {
            guard characters.indices.contains(index), isCodeCharacter(index - 1), isCodeCharacter(index + 1) else { return false }
            return "-/".contains(characters[index]) || (characters[index] == "." && characters[index - 1].isNumber && characters[index + 1].isNumber)
        }
        while isCodeCharacter(lower - 1) || isJoint(lower - 1) { lower -= 1 }
        while isCodeCharacter(upper) || isJoint(upper) { upper += 1 }
        return text.index(text.startIndex, offsetBy: lower)..<text.index(text.startIndex, offsetBy: upper)
    }

    private func isPlausible(_ suggestion: Suggestion) -> Bool {
        let text = suggestion.text.trimmingCharacters(in: .whitespaces)
        let digits = text.filter(\.isNumber).count
        // Never an amount, a date, a day and month ("09-01"), a quantity ("47,221"), or nothing but years ("2025", "2024 2025").
        guard (4...80).contains(text.count), !Patterns.isAmountOrDate(text), !lexicon.containsDateOrAmount(text),
              !Regex.isMatch(#"^(?:\d{1,2}[-/.]\d{1,2}\.?|\d{1,3}(?:[.,'’]\d{3})+|(?:19|20)\d{2}(?:[\s/\-–]+(?:19|20)\d{2})*)$"#, text) else { return false }
        let hasLetters = text.contains { $0.isLetter }
        let words = text.split(separator: " ").map(String.init)
        // A number or code has no plain word in it: "AB 123456" and "DE89 WEST 1234", but not "Abrechnung 2025".
        let isCode = words.allSatisfy { Regex.isMatch(codeWord, $0) }
        switch suggestion.category {
        case .address:
            // A street with its number or a postcode with its town: digits and at least one word.
            // And not a number with an ordinary word, such as "125 Tage".
            // Nor a short word with an ordinary one, such as "Am Standort 2".
            let nameWords: [Substring] = text.split(whereSeparator: { !$0.isLetter }).filter { $0.count > 1 }
            let isOnlyOrdinaryWords = nameWords.allSatisfy { lexicon.isStopWord($0) }
                || (nameWords.contains { $0.count > 2 } && nameWords.filter { $0.count > 2 }.allSatisfy { lexicon.isStopWord($0) })
            // And not a labelled number, such as "CIF B12345674".
            return digits >= 1 && !nameWords.isEmpty && !isOnlyOrdinaryWords && words.count >= 2 && !lexicon.startsWithNumberLabel(text)
        case .bank:
            return digits >= 5 && isCode
        case .contact:
            return digits >= 6 && !hasLetters
        case .id:
            // Numbers and codes, never a plain word. Short plain numbers ("1042") are mostly counts,
            // shop numbers or cheque numbers.
            return digits >= (hasLetters ? 3 : 5) && words.count <= 6 && isCode
        case .name, .code, .face, .signature, .manual:
            return false
        }
    }
}
