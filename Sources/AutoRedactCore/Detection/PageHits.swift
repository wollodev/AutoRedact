import Foundation

/// A sensitive span inside one line of text.
struct Hit {
    var range: Range<String.Index>
    let category: RedactionCategory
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
    func add(_ range: Range<String.Index>, inLine line: Int, as category: RedactionCategory) {
        let range = trimmed(range, in: page.lines[line].text)
        guard !range.isEmpty else { return }
        if hitsByLine[line].contains(where: { $0.range.contains(range) }) { return }
        hitsByLine[line].removeAll { range.contains($0.range) }
        hitsByLine[line].append(Hit(range: range, category: category))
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
