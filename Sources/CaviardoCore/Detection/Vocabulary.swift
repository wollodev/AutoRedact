import Foundation
import NaturalLanguage

/// A fixed format that is sensitive wherever it appears: an IBAN, a phone number, a street address.
struct PatternRule {
    let category: RedactionCategory
    let pattern: String
    /// The capture group to redact; 0 is the whole match.
    let group: Int
    /// An extra check on the matched text, for formats a regular expression cannot tell apart on its own.
    let isValid: ((Substring, Lexicon) -> Bool)?

    init(_ category: RedactionCategory, _ pattern: String, group: Int = 0, isValid: ((Substring, Lexicon) -> Bool)? = nil) {
        self.category = category
        self.pattern = pattern
        self.group = group
        self.isValid = isValid
    }
}

/// Everything the detectors need to know about one language or region. Pure data, no logic.
///
/// Label lists hold regular-expression fragments and are matched case-insensitively.
/// To support another language, add a file in `Languages/` and list it in `Vocabulary.all`.
struct Vocabulary {
    /// The language of the system's name tagger, if it has one for this language.
    var language: NLLanguage?
    /// The language code for text recognition, such as "de-DE".
    var ocrLanguage: String?

    /// Labels that introduce a number: "Kundennummer", "Account no.", "N° client".
    var numberLabels: [String] = []
    /// Labels that introduce a person when followed by a colon: "Mieter", "Tenant", "Locataire".
    var nameLabels: [String] = []
    /// Labels that introduce a phone number: "Tel", "Mobil", "Portable".
    var phoneLabels: [String] = []
    /// Labels that introduce a date of birth: "geb.", "date of birth".
    var birthLabels: [String] = []
    /// Labels that introduce an account number or the number of a bank: "Kontonummer", "BLZ", "Sort code".
    var bankLabels: [String] = []
    /// The months and their short forms without the full stop: "Januar", "Jan". Matched case-insensitively.
    var months: [String] = []

    /// Titles directly in front of a name: "Herr", "Mrs", "Mme". Case-sensitive.
    var titles: [String] = []
    /// Letter openings in front of a name: "Dear", "Hallo", "Cher". Case-sensitive.
    var greetings: [String] = []
    /// Plain words that join two names: "und", "and", "&".
    var nameConnectors: [String] = []
    /// Words that say where someone signs: "Unterschrift", "Signature", "Firma".
    var signatureWords: [String] = []
    /// What a letter ends with, just above the signature: "Mit freundlichen Grüßen", "Kind regards".
    var closings: [String] = []

    /// Fixed formats: phone numbers, national ID numbers, street addresses, postcodes.
    var rules: [PatternRule] = []

    /// Ordinary capitalized words that are never a name or a town: "Abrechnung", "Total", "Madame".
    var stopWords: Set<String> = []
}

extension Vocabulary {
    /// The vocabularies used by default. All of them are active at once, so mixed documents work.
    static let all: [Vocabulary] = [.universal, .german, .english, .french, .spanish, .italian, .dutch]

    /// The languages text recognition should look for, most important first.
    static var ocrLanguages: [String] { all.compactMap(\.ocrLanguage) }
}

/// The vocabularies of all active languages merged into the patterns the detectors use.
struct Lexicon {
    let rules: [PatternRule]
    let languages: [NLLanguage]

    /// Alternations (non-capturing groups) built from the label and title lists.
    let numberLabels: String
    let nameLabels: String
    let phoneLabels: String
    let birthLabels: String
    let bankLabels: String
    let titles: String
    let greetings: String
    let nameConnectors: String
    /// Matches a word that says where someone signs, or the closing of a letter. Case-insensitive.
    let signatureWord: String
    let closing: String

    /// A calendar date in digits or with the month as a word: "12.03.1980", "12 March 1980".
    let date: String
    /// Everything that says when or how much: dates, months, periods, times, amounts and quantities.
    private let datesAndAmounts: String

    private let stopWords: Set<String>
    private let connectorWords: Set<String>

    init(_ vocabularies: [Vocabulary]) {
        rules = vocabularies.flatMap(\.rules)
        languages = vocabularies.compactMap(\.language)
        numberLabels = Regex.anyOf(vocabularies.flatMap(\.numberLabels))
        nameLabels = Regex.anyOf(vocabularies.flatMap(\.nameLabels))
        phoneLabels = Regex.anyOf(vocabularies.flatMap(\.phoneLabels))
        birthLabels = Regex.anyOf(vocabularies.flatMap(\.birthLabels))
        bankLabels = Regex.anyOf(vocabularies.flatMap(\.bankLabels))
        // Longer names first, so "Sept" is not read as "Sep" with a stray letter.
        let months = Regex.anyOf(words: Set(vocabularies.flatMap(\.months)).sorted { ($0.count, $0) > ($1.count, $1) })
        date = Patterns.numericDate + "|" + Patterns.writtenDate(months: months)
        datesAndAmounts = date + "|" + Patterns.looseDates(months: months) + "|" + Patterns.amounts
        titles = Regex.anyOf(vocabularies.flatMap(\.titles))
        greetings = Regex.anyOf(vocabularies.flatMap(\.greetings))
        connectorWords = Set(vocabularies.flatMap(\.nameConnectors))
        nameConnectors = Regex.anyOf(words: connectorWords.sorted())
        signatureWord = "(?i)(?<!\\p{L})" + Regex.anyOf(vocabularies.flatMap(\.signatureWords)) + "(?!\\p{L})"
        closing = "(?i)(?<!\\p{L})" + Regex.anyOf(vocabularies.flatMap(\.closings)) + "(?!\\p{L})"
        stopWords = vocabularies.reduce(into: Set<String>()) { $0.formUnion($1.stopWords) }
    }

    /// True for ordinary words such as "Abrechnung" or "TOTAL" that must not be taken for a name or town.
    func isStopWord(_ word: some StringProtocol) -> Bool {
        let word = String(word)
        return stopWords.contains(word) || stopWords.contains(word.prefix(1).uppercased() + word.dropFirst().lowercased())
    }

    func isNameConnector(_ word: some StringProtocol) -> Bool {
        connectorWords.contains(String(word))
    }

    /// Where dates, times, amounts and quantities stand in a line. They stay visible, so nothing a
    /// model proposes may touch them. A date that text recognition misread ("14.0l.2026") counts too.
    func datesAndAmounts(in text: String) -> [Range<String.Index>] {
        func ranges(in text: String) -> [Range<String.Index>] {
            Regex.matches(datesAndAmounts, in: text) + Regex.matches(Patterns.yearRange, in: text).filter { Patterns.isYearRange(text[$0]) }
        }
        var found = ranges(in: text)
        let restored = Patterns.digitsRestored(in: text)
        if restored != text {
            // The restored text has the same characters in the same places, apart from the digits.
            found += ranges(in: restored).map { range in
                let start = restored.distance(from: restored.startIndex, to: range.lowerBound)
                let lower = text.index(text.startIndex, offsetBy: start)
                return lower..<text.index(lower, offsetBy: restored.distance(from: range.lowerBound, to: range.upperBound))
            }
        }
        return found
    }

    /// Whether a part of a line is, or reaches into, a date or an amount of that line.
    func touchesDateOrAmount(_ part: Substring) -> Bool {
        datesAndAmounts(in: part.base).contains { $0.overlaps(part.startIndex..<part.endIndex) }
    }

    /// Whether the text begins with a label for a number or a bank detail, such as "Kontonummer" or "Code guichet".
    func startsWithNumberLabel(_ text: some StringProtocol) -> Bool {
        Regex.isMatch("(?i)^(?:\(numberLabels)|\(bankLabels))(?!\\p{L})", String(text))
    }

    /// Whether a date, a time, an amount or a quantity stands anywhere in the text.
    func containsDateOrAmount(_ text: some StringProtocol) -> Bool {
        !datesAndAmounts(in: String(text)).isEmpty
    }

    /// A person's name of up to `extraWords` + 1 words, with optional initials, particles and connectors:
    /// "Max Mustermann", "J. de Vries", "Max und Erika Mustermann".
    func personName(extraWords: Int) -> String {
        let word = "\(Patterns.nameParticle)?\(Patterns.nameWord)"
        return "(?:\(Patterns.initials))?\(word)(?:\\s+(?:\(nameConnectors)\\s+)?\(word)){0,\(extraWords)}"
    }
}

/// Checks shared by the rules of several languages.
enum RuleCheck {
    /// "12345 Liter" is not a postcode and town, and neither is "12000 Kontonummer" after a bank's number:
    /// the word after the number must not be an ordinary word or a label.
    static func townIsNoStopWord(_ match: Substring, _ lexicon: Lexicon) -> Bool {
        guard let town = match.split(separator: " ").dropFirst().first else { return false }
        // The label may be longer than the match: "30004 Code" in "30004 Code guichet 00823".
        return !lexicon.isStopWord(town) && !lexicon.startsWithNumberLabel(match.base[town.startIndex...])
    }

    /// "Am Hang 3" is a street. "Im Januar 2026", "Im Jahr 2025", "Am Standort 2" and "Auf dem Kontoauszug
    /// 14. März" are not: the word must not be an ordinary one, and the number neither a year nor part of a date.
    static func isStreetAfterPreposition(_ match: Substring, _ lexicon: Lexicon) -> Bool {
        let words = match.split(separator: " ")
        guard let numberAt = words.firstIndex(where: { $0.first?.isNumber == true }), numberAt > words.startIndex else { return false }
        let number = Int(words[numberAt].prefix(while: \.isNumber)) ?? 0
        return !lexicon.isStopWord(words[numberAt - 1]) && !(1900...2099).contains(number) && !lexicon.touchesDateOrAmount(match)
    }

    /// "Tenant ID 55731" is a labelled number, not a town in Idaho.
    static func containsNoNumberLabel(_ match: Substring, _ lexicon: Lexicon) -> Bool {
        !Regex.isMatch("(?i)\\b\(lexicon.numberLabels)", String(match))
    }
}
