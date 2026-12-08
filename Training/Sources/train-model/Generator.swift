import AutoRedactCore
import Foundation

/// A line of text with the sensitive pieces marked: the tokens and one label per token.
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

    /// The share of lines with a person's name in them. It is fixed, so that adding templates for
    /// dates or numbers does not leave the model with fewer names to learn from.
    private let shareOfLinesWithName = 45

    func lines(count: Int, language: String, using random: inout SeededGenerator) -> [LabeledLine] {
        let templates = data.list(language)
        let withName = templates.filter { $0.contains("<{") }, withoutName = templates.filter { !$0.contains("<{") }
        return (0..<count).map { _ in
            let pool = Int.random(in: 0..<100, using: &random) < shareOfLinesWithName ? withName : withoutName
            return line(from: (pool.isEmpty ? templates : pool).randomElement(using: &random)!, language: language, using: &random)
        }
    }

    private func line(from template: String, language: String, using random: inout SeededGenerator) -> LabeledLine {
        // People often carry a name from another language.
        let nameLanguage = Int.random(in: 0..<100, using: &random) < 15 ? TrainingData.languages.randomElement(using: &random)! : language
        let upperCaseNames = Int.random(in: 0..<100, using: &random) < 6
        let upperCaseLine = Int.random(in: 0..<100, using: &random) < 5
        let markers: [String: RedactionCategory] = ["a:": .address, "b:": .bank, "c:": .contact, "i:": .id]

        var text = ""
        var spans: [(offsets: Range<Int>, category: RedactionCategory)] = []
        var open: (start: Int, category: RedactionCategory)?
        var rest = Substring(template)
        while let character = rest.first {
            rest = rest.dropFirst()
            switch character {
            case "<":
                // "<...>" is a name, "<a:...>" an address, and so on.
                if let category = markers[String(rest.prefix(2))] {
                    open = (text.count, category)
                    rest = rest.dropFirst(2)
                } else {
                    open = (text.count, .name)
                }
            case ">":
                if let span = open { spans.append((span.start..<text.count, span.category)) }
                open = nil
            case "{":
                guard let end = rest.firstIndex(of: "}") else { text.append(character); continue }
                var value = self.value(for: String(rest[..<end]), language: language, nameLanguage: nameLanguage, using: &random)
                if upperCaseNames, open?.category == .name { value = value.uppercased() }
                text += value
                rest = rest[rest.index(after: end)...]
            default: text.append(character)
            }
        }
        if upperCaseLine { text = text.uppercased() }
        // Headings and table cells also come in lower case ("mailing address"). A line with something marked keeps its capitals.
        if spans.isEmpty, Int.random(in: 0..<100, using: &random) < 10 { text = text.lowercased() }

        let tokenRanges = ModelTokenizer.tokens(in: text)
        let labels = tokenRanges.map { range -> String in
            let offset = text.distance(from: text.startIndex, to: range.lowerBound)
            return spans.first { $0.offsets.contains(offset) }.map { TrainedModel.label(for: $0.category) } ?? TrainedModel.otherLabel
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
        func chance(_ percent: Int) -> Bool { Int.random(in: 0..<100, using: &random) < percent }
        func digits(_ count: Int) -> String { String((0..<count).map { _ in Character(String(Int.random(in: 0...9, using: &random))) }) }
        func letters(_ count: Int) -> String { String((0..<count).map { _ in "ABCDEFGHJKLMNPQRSTUVWXYZ".randomElement(using: &random)! }) }
        func name(_ kind: String) -> String { chance(25) ? inventedWord(using: &random) : pick(names(kind, language: nameLanguage)) }
        func town() -> String { chance(40) ? inventedWord(using: &random) : pick(data.list("\(language).town")) }
        func houseNumber() -> String { String(Int.random(in: 1...199, using: &random)) + (chance(15) ? pick(["a", "b", "c", "A", "B"]) : "") }

        switch placeholder {
        // Every fourth name is invented, so the model learns from where a name stands and how it
        // looks, not only which names exist.
        case "first": return name("first")
        case "last": return name("last")
        case "initial": return String(pick(names("first", language: nameLanguage)).prefix(1)) + "."
        case "pseudo": return inventedWord(using: &random)
        // An invented ordinary word: "Tavorung", "Belmation". Teaches the endings of words that are not names.
        case "noun": return inventedWord(using: &random, ending: pick(data.list("\(language).suffix")))
        case "org": return pick(data.list("\(language).org"))
        case "company": return pick(data.list("\(language).company"))
        case "town": return town()
        case "word": return pick(data.list("\(language).word"))
        case "idlabel": return pick(data.list("\(language).idlabel"))
        case "zip": return digits(language == "nl" ? 4 : 5)
        case "num": return digits(Int.random(in: 1...9, using: &random))
        case "year": return "20" + digits(2)
        case "amount":
            let pointDecimal = language == "en" || chance(8)
            var whole = digits(Int.random(in: 1...3, using: &random))
            if chance(35) { whole += (pointDecimal ? pick([",", "'", ""]) : pick([".", " ", ""])) + digits(3) }
            let amount = (chance(10) ? "-" : "") + whole + (pointDecimal ? "." : ",") + digits(2)
            let currencies: [String: [String]] = ["de": ["€", "EUR", "Euro", "CHF"], "en": ["£", "$", "USD", "GBP"], "fr": ["€", "EUR", "euros"],
                                                  "es": ["€", "EUR", "euros"], "it": ["€", "EUR", "euro"], "nl": ["€", "EUR", "euro"]]
            let currency = pick(currencies[language] ?? ["€"])
            if chance(15) { return amount }
            let isSymbolBefore = ["£", "$"].contains(currency) || (currency == "CHF" && chance(70)) || (currency == "€" && language == "nl") || chance(8)
            return isSymbolBefore ? currency + (currency.count > 1 || chance(30) ? " " : "") + amount : amount + " " + currency
        // Dates come in every form a document may use, so the model learns to leave all of them alone.
        case "date":
            let day = Int.random(in: 1...31, using: &random), month = Int.random(in: 1...12, using: &random)
            let year = chance(75) ? "20" + pick(["1", "2"]) + digits(1) : (chance(50) ? "19" : "20") + digits(2)
            func padded(_ number: Int) -> String { number < 10 ? "0\(number)" : String(number) }
            let monthName = pick(data.list("\(language).month"))
            let shortYear = String(year.suffix(2))
            let ordinary = ["de": ".", "nl": "-"][language] ?? "/"
            let numeric: [String] = [
                padded(day) + ordinary + padded(month) + ordinary + year, padded(day) + ordinary + padded(month) + ordinary + year,
                String(day) + ordinary + String(month) + ordinary + year, padded(day) + ordinary + padded(month) + ordinary + shortYear,
                padded(day) + "." + padded(month) + "." + year, padded(day) + "/" + padded(month) + "/" + year, padded(day) + "-" + padded(month) + "-" + year,
                year + "-" + padded(month) + "-" + padded(day), padded(day) + ". " + padded(month) + ". " + year, padded(day) + "." + padded(month) + ".",
            ]
            let written: [String]
            switch language {
            case "de": written = ["\(day). \(monthName) \(year)", "\(day). \(monthName) \(year)", "\(day).\(monthName) \(year)", "\(day) \(monthName) \(year)", "\(day). \(monthName)"]
            case "en": written = ["\(day) \(monthName) \(year)", "\(monthName) \(day), \(year)", "\(monthName) \(day) \(year)", "\(day)\(pick(["st", "nd", "rd", "th"])) \(monthName) \(year)",
                                  padded(month) + "/" + padded(day) + "/" + year, "\(day) \(monthName)"]
            case "fr": written = ["\(day) \(monthName) \(year)", "\(day) \(monthName) \(year)", "1er \(monthName) \(year)", "\(day) \(monthName)"]
            case "es": written = ["\(day) de \(monthName) de \(year)", "\(day) de \(monthName) de \(year)", "\(day) \(monthName) \(year)", "\(day) de \(monthName)"]
            case "it": written = ["\(day) \(monthName) \(year)", "\(day) \(monthName) \(year)", "\(day)° \(monthName) \(year)", "\(day) \(monthName)"]
            default: written = ["\(day) \(monthName) \(year)", "\(day) \(monthName) \(year)", "\(day) \(monthName)"]
            }
            return chance(65) ? pick(numeric) : pick(written)
        // A month of a year: "Januar 2026", "Jan. 2026", "01/2026".
        case "month":
            let month = Int.random(in: 1...12, using: &random), year = "20" + pick(["1", "2"]) + digits(1)
            let monthName = pick(data.list("\(language).month"))
            let number = month < 10 ? "0\(month)" : String(month)
            if chance(65) { return language == "es" && chance(50) ? "\(monthName) de \(year)" : "\(monthName) \(year)" }
            return pick([number + "/" + year, number + "/" + year, number + "." + year, number + "-" + year, String(month) + "/" + year, year + "-" + number])
        // Two years as a period: "2025/2026", "2024/25".
        case "years":
            let first = Int.random(in: 2010...2028, using: &random)
            return pick(["\(first)/\(first + 1)", "\(first)/\(String(first + 1).suffix(2))", "\(first)-\(first + 1)", "\(first) / \(first + 1)", "\(first)–\(first + 1)"])
        case "time":
            let hour = Int.random(in: 0...23, using: &random), minute = Int.random(in: 0...59, using: &random)
            func padded(_ number: Int) -> String { number < 10 ? "0\(number)" : String(number) }
            let time = (chance(60) ? padded(hour) : String(hour)) + ":" + padded(minute)
            return chance(12) ? time + ":" + padded(Int.random(in: 0...59, using: &random)) : time

        case "street":
            if chance(25) { return pick(data.list("\(language).street")) }
            let base = chance(50) ? inventedWord(using: &random) : pick(names("last", language: language)).replacingOccurrences(of: " ", with: "-")
            switch language {
            case "de":
                if chance(15) { return pick(["Am ", "Zur ", "Im ", "An der ", "Zum "]) + (chance(50) ? "Alten " : "") + inventedWord(using: &random) + " " + houseNumber() }
                return base + pick(["straße", "weg", "gasse", "allee", "platz", "ring", "grund", "hof", "damm", "ufer", "str.", "-Straße", " Straße", " Weg"]) + " " + houseNumber()
                    + (chance(8) ? "/" + digits(1) : "")
            case "en":
                return (chance(12) ? pick(["Flat ", "Unit ", "Apt "]) + digits(1) + ", " : "") + String(Int.random(in: 1...3999, using: &random)) + " " + base + " "
                    + pick(["Street", "Road", "Avenue", "Lane", "Close", "Drive", "Court", "Terrace", "Gardens", "Way", "Row", "Crescent"]) + (chance(10) ? ", Apt " + digits(1) + letters(1) : "")
            case "fr":
                return String(Int.random(in: 1...199, using: &random)) + (chance(8) ? " bis" : "") + " " + pick(["rue", "avenue", "boulevard", "chemin", "impasse", "allée", "place", "quai"])
                    + " " + pick(["de la ", "des ", "du ", "", ""]) + base
            case "es":
                return pick(["Calle ", "Calle de ", "Avenida de ", "Plaza de ", "Paseo de ", "C/ "]) + base + " " + String(Int.random(in: 1...199, using: &random))
                    + (chance(30) ? ", " + digits(1) + "º " + letters(1) : "")
            case "it":
                return pick(["Via ", "Viale ", "Piazza ", "Corso ", "Vicolo ", "Via dei "]) + base + " " + String(Int.random(in: 1...199, using: &random)) + (chance(10) ? ", interno " + digits(1) : "")
            default:
                return base + pick(["straat", "laan", "weg", "singel", "gracht", "plein", "kade", "dijk"]) + " " + houseNumber() + (chance(8) ? pick(["-B", " bis", "-II"]) : "")
            }
        case "ziptown":
            switch language {
            case "de": return digits(chance(20) ? 4 : 5) + " " + town()
            case "en":
                return chance(50) ? town() + " " + letters(Int.random(in: 1...2, using: &random)) + digits(Int.random(in: 1...2, using: &random)) + " " + digits(1) + letters(2)
                    : town() + ", " + pick(["NY", "CA", "TX", "WI", "OR", "NJ", "IL", "FL", "WA", "MA"]) + " " + digits(5)
            case "nl": return digits(4) + " " + letters(2) + " " + town()
            default: return digits(5) + " " + town()
            }

        case "iban":
            let country = pick(["de": ["DE", "DE", "DE", "AT", "CH"], "en": ["GB"], "fr": ["FR"], "es": ["ES"], "it": ["IT"], "nl": ["NL", "NL", "BE"]][language] ?? ["DE"])
            let body: String
            switch country {
            case "GB", "NL": body = letters(4) + digits(country == "GB" ? 14 : 10)
            case "IT": body = letters(1) + digits(22)
            case "FR": body = digits(10) + (chance(30) ? digits(8) + letters(1) + digits(4) : digits(13))
            case "AT": body = digits(16)
            case "CH": body = digits(17)
            case "BE": body = digits(12)
            case "ES": body = digits(20)
            default: body = digits(18)
            }
            let compact = country + digits(2) + body
            if chance(25) { return compact }
            return stride(from: 0, to: compact.count, by: 4).map { String(compact.dropFirst($0).prefix(4)) }.joined(separator: " ")
        case "bic": return letters(4) + pick(["DE", "AT", "CH", "GB", "FR", "ES", "IT", "NL"]) + pick([letters(2), letters(1) + digits(1), digits(1) + letters(1)]) + (chance(50) ? pick(["XXX", letters(3), digits(3)]) : "")
        case "account":
            if chance(12) { return digits(3) + " " + digits(3) + " " + digits(Int.random(in: 2...4, using: &random)) }
            return digits(Int.random(in: 7...11, using: &random))
        // The number of a bank: the German Bankleitzahl has eight digits, the Austrian one five.
        case "blz":
            let number = digits(8)
            if chance(8) { return digits(5) }
            if chance(30) { return number.prefix(3) + " " + number.dropFirst(3).prefix(3) + " " + number.suffix(2) }
            if chance(10) { return number.prefix(4) + " " + number.suffix(4) }
            return number
        // The shorter numbers of a bank and its branch in France, Spain and Italy.
        case "bankcode": return digits(chance(50) ? 5 : 4)
        case "sortcode": return digits(2) + "-" + digits(2) + "-" + digits(2)

        case "phone":
            switch language {
            case "de": return pick(["0\(digits(3)) / \(digits(3)) \(digits(2)) \(digits(2))", "01\(digits(2)) \(digits(7))", "+49 \(digits(3)) \(digits(7))", "0\(digits(2))-\(digits(7))", "0\(digits(4)) \(digits(6))", "0\(digits(2)) \(digits(3)) \(digits(2)) \(digits(2))"])
            case "en": return pick(["0\(digits(4)) \(digits(3)) \(digits(4))", "07\(digits(3)) \(digits(6))", "(\(digits(3))) \(digits(3))-\(digits(4))", "\(digits(3))-\(digits(3))-\(digits(4))", "+44 \(digits(2)) \(digits(4)) \(digits(4))", "+1 \(digits(3)) \(digits(3)) \(digits(4))"])
            case "fr": return pick(["0\(digits(1)) \(digits(2)) \(digits(2)) \(digits(2)) \(digits(2))", "+33 \(digits(1)) \(digits(2)) \(digits(2)) \(digits(2)) \(digits(2))", "0\(digits(1)).\(digits(2)).\(digits(2)).\(digits(2)).\(digits(2))"])
            case "es": return pick(["6\(digits(2)) \(digits(3)) \(digits(3))", "9\(digits(1)) \(digits(3)) \(digits(2)) \(digits(2))", "+34 6\(digits(2)) \(digits(3)) \(digits(3))", "9\(digits(2)) \(digits(2)) \(digits(2)) \(digits(2))"])
            case "it": return pick(["3\(digits(2)) \(digits(3)) \(digits(4))", "0\(digits(2)) \(digits(3)) \(digits(4))", "+39 0\(digits(1)) \(digits(7))", "0\(digits(1)) \(digits(8))"])
            default: return pick(["06-\(digits(8))", "06 \(digits(8))", "0\(digits(2)) \(digits(3)) \(digits(2)) \(digits(2))", "+31 6 \(digits(8))", "0\(digits(2))-\(digits(7))"])
            }
        case "email":
            func plain(_ text: String) -> String {
                text.lowercased().folding(options: .diacriticInsensitive, locale: nil).filter { $0.isLetter || $0 == "-" }
            }
            let first = plain(pick(names("first", language: nameLanguage))), last = plain(pick(names("last", language: nameLanguage)))
            let domain = pick(["example.com", "example.org", "example." + (language == "en" ? "co.uk" : language), plain(inventedWord(using: &random)) + ".example", "mail.example"])
            return pick([first + "." + last, String(first.prefix(1)) + "." + last, last, first + digits(2), "info", "service", "kontakt", last + "." + first]) + "@" + domain

        case "id":
            // Numbers of contracts, claims and invoices often carry their year: "CL-2026-004418", "2026/00417".
            // The year in them is no date.
            if chance(14) {
                let year = "20" + pick(["1", "2"]) + digits(1), number = digits(Int.random(in: 3...6, using: &random))
                return pick([letters(2) + "-" + year + "-" + number, letters(2) + "-" + year + "-" + number, letters(3) + "-" + year + "-" + number,
                             year + "-" + number, year + "/" + number, letters(2) + " " + year + "/" + number, letters(1) + year + number,
                             letters(2) + "-" + number + "-" + year, letters(2) + "/" + year + "/" + number])
            }
            return pick([digits(Int.random(in: 5...12, using: &random)), digits(3) + " " + digits(4) + " " + digits(3), letters(2) + "-" + digits(6),
                         digits(2) + "/" + digits(3) + "/" + digits(5), letters(1) + "-" + digits(7), letters(1) + digits(9), digits(1) + letters(3) + digits(10),
                         digits(3) + "." + digits(4) + "." + digits(4) + "." + digits(2), letters(2) + "-" + digits(4) + "-" + digits(5), digits(8) + letters(1),
                         letters(3) + "-" + digits(4) + "-" + digits(4), digits(4) + "-" + digits(4), letters(2) + " " + digits(2) + " " + digits(2) + " " + digits(2) + " " + letters(1),
                         letters(6) + digits(2) + letters(1) + digits(2) + letters(1) + digits(3) + letters(1), digits(2) + " " + digits(7) + " " + digits(2)])
        default: preconditionFailure("Unknown placeholder {\(placeholder)}")
        }
    }
}
