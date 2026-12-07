import AutoRedactCore
import Foundation

/// A line of text with the name pieces marked: the tokens and one label per token.
struct LabeledLine {
    let text: String
    let tokens: [String]
    let labels: [String]
}

/// Repeatable random numbers, so the same command always produces the same training lines.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// The name lists, word lists and line templates in `Data/`, by section such as "de.first" or "fr".
struct TrainingData {
    static let languages = ["de", "en", "fr", "es", "it", "nl"]
    private var sections: [String: [String]] = [:]

    init(folder: URL) throws {
        try read(folder.appendingPathComponent("names.txt"))
        try read(folder.appendingPathComponent("templates.txt"))
    }

    private mutating func read(_ file: URL) throws {
        var section: String?
        for line in try String(contentsOf: file, encoding: .utf8).components(separatedBy: .newlines) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("["), line.hasSuffix("]") { section = String(line.dropFirst().dropLast()); continue }
            guard let section else { continue }
            // Template sections ("de") hold one template per line. List sections ("de.town") hold entries
            // separated by whitespace, where an underscore stands for a space.
            sections[section, default: []] += section.contains(".")
                ? line.split(whereSeparator: \.isWhitespace).map { $0.replacingOccurrences(of: "_", with: " ") }
                : [line]
        }
    }

    func list(_ name: String) -> [String] { sections[name] ?? [] }
}

/// Fills the templates with names, towns and numbers.
struct LineGenerator {
    let data: TrainingData
    /// Names with these positions in their lists are kept out of training, to test on unseen names.
    let usesHeldOutNames: Bool
    private let heldOutEvery = 7

    private func names(_ kind: String, language: String) -> [String] {
        data.list("\(language).\(kind)").enumerated()
            .filter { ($0.offset % heldOutEvery == 0) == usesHeldOutNames }
            .map(\.element)
    }

    func lines(count: Int, language: String, using random: inout SeededGenerator) -> [LabeledLine] {
        let templates = data.list(language)
        return (0..<count).map { _ in line(from: templates.randomElement(using: &random)!, language: language, using: &random) }
    }

    private func line(from template: String, language: String, using random: inout SeededGenerator) -> LabeledLine {
        // People often carry a name from another language.
        let nameLanguage = Int.random(in: 0..<100, using: &random) < 15 ? TrainingData.languages.randomElement(using: &random)! : language
        let upperCaseNames = Int.random(in: 0..<100, using: &random) < 6
        let upperCaseLine = Int.random(in: 0..<100, using: &random) < 5

        var text = ""
        var nameSpans: [Range<Int>] = []
        var nameStart: Int?
        var rest = Substring(template)
        while let character = rest.first {
            rest = rest.dropFirst()
            switch character {
            case "<": nameStart = text.count
            case ">":
                if let start = nameStart { nameSpans.append(start..<text.count) }
                nameStart = nil
            case "{":
                guard let end = rest.firstIndex(of: "}") else { text.append(character); continue }
                var value = self.value(for: String(rest[..<end]), language: language, nameLanguage: nameLanguage, using: &random)
                if upperCaseNames, nameStart != nil { value = value.uppercased() }
                text += value
                rest = rest[rest.index(after: end)...]
            default: text.append(character)
            }
        }
        if upperCaseLine { text = text.uppercased() }
        // Headings and table cells also come in lower case ("mailing address"). A line with a name keeps its capitals.
        if nameSpans.isEmpty, Int.random(in: 0..<100, using: &random) < 10 { text = text.lowercased() }

        let characters = Array(text)
        precondition(characters.count == text.count)
        let tokenRanges = NameTokenizer.tokens(in: text)
        let labels = tokenRanges.map { range -> String in
            let offset = text.distance(from: text.startIndex, to: range.lowerBound)
            return nameSpans.contains { $0.contains(offset) } ? TrainedNameModel.nameLabel : "O"
        }
        return LabeledLine(text: text, tokens: tokenRanges.map { String(text[$0]) }, labels: labels)
    }

    /// A capitalized word that exists nowhere, such as "Tavorin" or "Belmaske".
    private func inventedWord(using random: inout SeededGenerator, ending: String? = nil) -> String {
        let starts = ["b", "br", "d", "f", "g", "gr", "h", "k", "kl", "l", "m", "n", "p", "r", "s", "sch", "st", "t", "tr", "v", "w", "z", "ch", "j", ""]
        let vowels = ["a", "e", "i", "o", "u", "a", "e", "o", "ei", "au", "ie", "ä", "ö", "ü", "é", "ou"]
        let ends = ["", "n", "r", "s", "l", "t", "ck", "nn", "rt", "ng", "x", "tz", "lli", "ro", "ski", "sen", "mann", "er", "in", "es"]
        var word = ""
        for _ in 0..<Int.random(in: 2...3, using: &random) {
            word += starts.randomElement(using: &random)! + vowels.randomElement(using: &random)!
        }
        word += ending ?? ends.randomElement(using: &random)!
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    private func value(for placeholder: String, language: String, nameLanguage: String, using random: inout SeededGenerator) -> String {
        func pick(_ list: [String]) -> String { list.randomElement(using: &random) ?? "" }
        func digits(_ count: Int) -> String { String((0..<count).map { _ in Character(String(Int.random(in: 0...9, using: &random))) }) }
        switch placeholder {
        // Every fourth name is invented, so the model learns from where a name stands and how it
        // looks, not only which names exist.
        case "first": return Int.random(in: 0..<4, using: &random) == 0 ? inventedWord(using: &random) : pick(names("first", language: nameLanguage))
        case "last": return Int.random(in: 0..<4, using: &random) == 0 ? inventedWord(using: &random) : pick(names("last", language: nameLanguage))
        case "pseudo": return inventedWord(using: &random)
        // An invented ordinary word: "Tavorung", "Belmation". Teaches the endings of words that are not names.
        case "noun": return inventedWord(using: &random, ending: pick(data.list("\(language).suffix")))
        case "org": return pick(data.list("\(language).org"))
        case "initial": return String(pick(names("first", language: nameLanguage)).prefix(1)) + "."
        case "company": return pick(data.list("\(language).company"))
        case "street": return pick(data.list("\(language).street"))
        case "town": return pick(data.list("\(language).town"))
        case "word": return pick(data.list("\(language).word"))
        case "zip": return digits(language == "nl" ? 4 : 5)
        case "num": return digits(Int.random(in: 1...9, using: &random))
        case "year": return "20" + digits(2)
        case "phone": return "0" + digits(3) + " " + digits(6)
        case "amount":
            let amount = digits(Int.random(in: 1...4, using: &random)) + (language == "en" ? "." : ",") + digits(2)
            return language == "en" ? "£" + amount : amount + " €"
        case "date":
            let separator = language == "de" ? "." : language == "nl" ? "-" : "/"
            return [String(Int.random(in: 1...28, using: &random)), String(Int.random(in: 1...12, using: &random)), "20" + digits(2)].joined(separator: separator)
        default: preconditionFailure("Unknown placeholder {\(placeholder)}")
        }
    }
}
