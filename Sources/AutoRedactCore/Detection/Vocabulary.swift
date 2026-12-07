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
    /// The language of the on-device name model, if it has one for this language.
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

    /// Titles directly in front of a name: "Herr", "Mrs", "Mme". Case-sensitive.
    var titles: [String] = []
    /// Letter openings in front of a name: "Dear", "Hallo", "Cher". Case-sensitive.
    var greetings: [String] = []
    /// Plain words that join two names: "und", "and", "&".
    var nameConnectors: [String] = []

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
    let titles: String
    let greetings: String
    let nameConnectors: String

    private let stopWords: Set<String>
    private let connectorWords: Set<String>

    init(_ vocabularies: [Vocabulary]) {
        rules = vocabularies.flatMap(\.rules)
        languages = vocabularies.compactMap(\.language)
        numberLabels = Regex.anyOf(vocabularies.flatMap(\.numberLabels))
        nameLabels = Regex.anyOf(vocabularies.flatMap(\.nameLabels))
        phoneLabels = Regex.anyOf(vocabularies.flatMap(\.phoneLabels))
        birthLabels = Regex.anyOf(vocabularies.flatMap(\.birthLabels))
        titles = Regex.anyOf(vocabularies.flatMap(\.titles))
        greetings = Regex.anyOf(vocabularies.flatMap(\.greetings))
        connectorWords = Set(vocabularies.flatMap(\.nameConnectors))
        nameConnectors = Regex.anyOf(words: connectorWords.sorted())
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

    /// A person's name of up to `extraWords` + 1 words, with optional initials, particles and connectors:
    /// "Max Mustermann", "J. de Vries", "Max und Erika Mustermann".
    func personName(extraWords: Int) -> String {
        let word = "\(Patterns.nameParticle)?\(Patterns.nameWord)"
        return "(?:\(Patterns.initials))?\(word)(?:\\s+(?:\(nameConnectors)\\s+)?\(word)){0,\(extraWords)}"
    }
}

/// Checks shared by the rules of several languages.
enum RuleCheck {
    /// "12345 Liter" is not a postcode and town: the word after the number must not be an ordinary word.
    static func townIsNoStopWord(_ match: Substring, _ lexicon: Lexicon) -> Bool {
        guard let town = match.split(separator: " ").dropFirst().first else { return false }
        return !lexicon.isStopWord(town)
    }

    /// "Tenant ID 55731" is a labelled number, not a town in Idaho.
    static func containsNoNumberLabel(_ match: Substring, _ lexicon: Lexicon) -> Bool {
        !Regex.isMatch("(?i)\\b\(lexicon.numberLabels)", String(match))
    }
}
