/// Finds a value by the label in front of it: "Kundennummer: 4711", "Tel. 0221 123456", "geb. 12.03.1980".
///
/// The value may follow on the same line, or stand in the next cell when the label is alone on its
/// line, as in forms and tables: to the right, or below when the label heads a column.
struct LabeledValueDetector: SpanDetector {
    let category: RedactionCategory
    /// Alternation of the labels, matched case-insensitively.
    let labels: String
    /// Pattern of the value that follows a label.
    let value: String
    /// Rejects values that only look right, such as an amount after "Rechnungsnummer".
    var accepts: (Substring) -> Bool = { _ in true }

    func detect(in page: TextPage, hits: PageHits) {
        let separator = #"\s*\.?\s*:?\s*[#]?\s*"#
        // The value never starts with another label: in a table header such as
        // "Kundennummer Rechnungsnummer 4711" the number belongs to the second label.
        let labelWithValue = "(?i)\\b\(labels)\(separator)(?!\(labels))(\(value))"
        let labelAlone = "(?i)^\\W*\(labels)\\s*[:.\\#]?\\s*$"
        let valueAtStart = "(?i)^\\s*:?\\s*\\#?\\s*(?!\(labels))(\(value))"

        for (index, line) in page.lines.enumerated() {
            for range in Regex.matches(labelWithValue, in: line.text, group: 1) where accepts(line.text[range]) {
                hits.add(range, inLine: index, as: category)
            }

            guard Regex.isMatch(labelAlone, line.text) else { continue }
            // In the header row of a table the cell to the right is the next label, and the value stands below.
            for neighbor in [page.nearestLine(.right, of: index), page.nearestLine(.below, of: index)].compactMap({ $0 }) {
                let neighborText = page.lines[neighbor].text
                if let range = Regex.firstMatch(valueAtStart, in: neighborText, group: 1), accepts(neighborText[range]) {
                    hits.add(range, inLine: neighbor, as: category)
                    break
                }
            }
        }
    }
}

extension LabeledValueDetector {
    /// Customer, contract, meter, tax and similar numbers.
    static func numbers(_ lexicon: Lexicon) -> LabeledValueDetector {
        LabeledValueDetector(category: .id, labels: lexicon.numberLabels, value: Patterns.labeledNumber) { value in
            value.contains(where: \.isNumber) && !Patterns.isAmountOrDate(value)
        }
    }

    static func phoneNumbers(_ lexicon: Lexicon) -> LabeledValueDetector {
        LabeledValueDetector(category: .contact, labels: lexicon.phoneLabels, value: Patterns.labeledPhoneNumber) { value in
            !Patterns.isAmountOrDate(value)
        }
    }

    /// The only dates that are redacted: a date of birth identifies a person.
    static func birthDates(_ lexicon: Lexicon) -> LabeledValueDetector {
        LabeledValueDetector(category: .id, labels: lexicon.birthLabels, value: lexicon.date)
    }

    /// Account numbers and the numbers of a bank: "Konto-Nr. 0532013000", "BLZ 370 400 44", "Sort code 20-45-77".
    static func bankNumbers(_ lexicon: Lexicon) -> LabeledValueDetector {
        LabeledValueDetector(category: .bank, labels: lexicon.bankLabels, value: Patterns.bankNumber) { value in
            value.filter(\.isNumber).count >= 5 && !lexicon.touchesDateOrAmount(value)
        }
    }

    /// The BIC of a bank: "BIC COBADEFFXXX", "SWIFT/BIC: WESTGB22".
    static func bankCodes(_ lexicon: Lexicon) -> LabeledValueDetector {
        LabeledValueDetector(category: .bank, labels: #"(?:BIC|SWIFT)(?:\s?[-/]\s?(?:BIC|SWIFT|Code))?(?:\sCode)?"#, value: Patterns.bic,
                             accepts: { Patterns.isBIC($0) })
    }
}
