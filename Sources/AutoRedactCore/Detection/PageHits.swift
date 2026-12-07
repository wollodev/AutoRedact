import Foundation

/// A sensitive span inside one line of text.
struct Hit {
    var range: Range<String.Index>
    let category: RedactionCategory
    /// Whether the hit is certain enough to be searched for in the rest of the document.
    /// A guess by the language model is not: repeating it would multiply its mistakes.
    var isConfirmed = true
}

/// The hits found on one page so far. Detectors add to it and may look at what earlier detectors found.
final class PageHits {
    private let page: TextPage
    private var hitsByLine: [[Hit]]

    init(page: TextPage) {
        self.page = page
        hitsByLine = page.lines.map { _ in [] }
    }

    /// The hits of a line, from left to right.
    func hits(inLine line: Int) -> [Hit] {
        hitsByLine[line].sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// Records a hit. Surrounding whitespace and trailing punctuation are trimmed, and of two hits
    /// where one contains the other only the larger one is kept.
    func add(_ range: Range<String.Index>, inLine line: Int, as category: RedactionCategory, isConfirmed: Bool = true) {
        let range = trimmed(range, in: page.lines[line].text)
        guard !range.isEmpty else { return }
        if hitsByLine[line].contains(where: { $0.range.contains(range) }) { return }
        // A larger hit replaces the ones inside it and stays confirmed if one of them was.
        let replaced = hitsByLine[line].filter { range.contains($0.range) }
        hitsByLine[line].removeAll { range.contains($0.range) }
        let isConfirmed = isConfirmed || replaced.contains(where: \.isConfirmed)
        hitsByLine[line].append(Hit(range: range, category: category, isConfirmed: isConfirmed))
    }

    /// The towns found after a postcode on this page. A town is not taken for a name elsewhere
    /// on the page, as in "Sitz München" in a letter footer.
    func towns() -> Set<String> {
        let postcodeAndTown = "^(?:\(Patterns.fiveDigitPostcodeAndTown)|\(Patterns.fourDigitPostcodeAndTown))$"
        var towns = Set<String>()
        for (index, line) in page.lines.enumerated() {
            for hit in hitsByLine[index] where hit.category == .address && Regex.isMatch(postcodeAndTown, String(line.text[hit.range])) {
                for word in line.text[hit.range].split(whereSeparator: { !$0.isLetter }) where word.count >= 3 && word.first?.isUppercase == true {
                    towns.insert(String(word))
                }
            }
        }
        return towns
    }

    /// How much of a line is covered by address hits, from 0 to 1.
    func addressShare(ofLine line: Int) -> Double {
        let text = page.lines[line].text
        guard !text.isEmpty else { return 0 }
        let covered = hitsByLine[line].filter { $0.category == .address }
            .reduce(0) { $0 + text.distance(from: $1.range.lowerBound, to: $1.range.upperBound) }
        return Double(covered) / Double(text.count)
    }

    private func trimmed(_ range: Range<String.Index>, in text: String) -> Range<String.Index> {
        var range = range
        while range.lowerBound < range.upperBound, text[range.lowerBound].isWhitespace {
            range = text.index(after: range.lowerBound)..<range.upperBound
        }
        while range.lowerBound < range.upperBound {
            let last = text[text.index(before: range.upperBound)]
            guard last.isWhitespace || ",;:".contains(last) else { break }
            range = range.lowerBound..<text.index(before: range.upperBound)
        }
        return range
    }
}

private extension Range where Bound == String.Index {
    func contains(_ other: Range<String.Index>) -> Bool {
        lowerBound <= other.lowerBound && upperBound >= other.upperBound
    }
}
