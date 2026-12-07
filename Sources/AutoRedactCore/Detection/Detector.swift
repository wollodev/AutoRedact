import CoreGraphics
import Foundation

/// Finds sensitive information in recognized text. Amounts, dates and cost items are left alone.
///
/// The detector itself knows nothing about languages or formats. It runs a list of small detectors
/// (see `Detectors/`) that take their words and patterns from the vocabularies in `Languages/`.
public struct Detector {
    private let lexicon: Lexicon
    private let pageDetectors: [SpanDetector]
    private let repeatedNames: RepeatedNameDetector

    public init() {
        self.init(vocabularies: Vocabulary.all)
    }

    init(vocabularies: [Vocabulary]) {
        let lexicon = Lexicon(vocabularies)
        self.lexicon = lexicon
        // The order matters: later detectors build on what earlier ones found.
        pageDetectors = [
            PatternDetector(lexicon: lexicon),
            LabeledValueDetector.numbers(lexicon),
            LabeledValueDetector.phoneNumbers(lexicon),
            LabeledValueDetector.birthDates(lexicon),
            SplitIBANDetector(),
            ShortPostcodeDetector(lexicon: lexicon),
            NamePhraseDetector(lexicon: lexicon),
            AddressBlockNameDetector(lexicon: lexicon),
            SuggestedNameDetector(lexicon: lexicon),
            NameTaggerDetector(lexicon: lexicon),
        ]
        repeatedNames = RepeatedNameDetector(lexicon: lexicon)
    }

    /// The areas to black out, for the given pages of recognized text.
    public func detect(pages: [[TextLine]]) -> [Finding] {
        analyze(pages: pages).findings
    }

    /// Returns the findings and, per page, the recognized text with every finding replaced by a
    /// placeholder such as `[NAME]`. The text is safe to hand to tools that must not see the original.
    ///
    /// `suggestedNames` holds, per page, the names of people that `SystemNameModel` found; leave it out
    /// (or pass nil for a page) where the model was not asked.
    public func analyze(pages: [[TextLine]], suggestedNames: [[String]?] = []) -> (findings: [Finding], redactedText: [String]) {
        let pages = pages.enumerated().map { index, lines in
            TextPage(lines: lines, suggestedNames: index < suggestedNames.count ? suggestedNames[index] : nil)
        }
        let hits = self.hits(on: pages)

        var findings: [Finding] = []
        var redactedText: [String] = []
        for (pageIndex, (page, pageHits)) in zip(pages, hits).enumerated() {
            findings += self.findings(on: page, hits: pageHits, pageIndex: pageIndex)
            redactedText.append(self.redactedText(of: page, hits: pageHits))
        }
        return (findings, redactedText)
    }

    /// The rows of a page on which a full name could stand, as text for `SystemNameModel`. The model only
    /// reads these, which keeps it fast. Empty when no row qualifies.
    public func rowsThatMayNameAPerson(on lines: [TextLine]) -> String {
        let page = TextPage(lines: lines)
        return page.rows()
            .map { row in row.map { page.lines[$0].text }.joined(separator: "\t") }
            .filter { NameCandidate.mayContainFullName($0, lexicon: lexicon) }
            .joined(separator: "\n")
    }

    /// The sensitive spans of every page, before they are turned into boxes and placeholders.
    func hits(on pages: [TextPage]) -> [PageHits] {
        let hits = pages.map { page -> PageHits in
            let pageHits = PageHits(page: page)
            for detector in pageDetectors { detector.detect(in: page, hits: pageHits) }
            return pageHits
        }
        repeatedNames.detect(in: pages, hits: hits)
        return hits
    }

    private func findings(on page: TextPage, hits: PageHits, pageIndex: Int) -> [Finding] {
        page.lines.enumerated().flatMap { index, line in
            hits.hits(inLine: index).map { hit in
                let box = line.box(for: hit.range)
                let padding = box.height * 0.12
                return Finding(pageIndex: pageIndex, rect: box.insetBy(dx: -padding, dy: -padding),
                               category: hit.category, text: String(line.text[hit.range]))
            }
        }
    }

    /// The page as text, row by row, with placeholders instead of the hits.
    private func redactedText(of page: TextPage, hits: PageHits) -> String {
        let redactedLines = page.lines.enumerated().map { index, line -> String in
            var result = ""
            var cursor = line.text.startIndex
            for hit in hits.hits(inLine: index) where hit.range.upperBound > cursor {
                if hit.range.lowerBound > cursor { result += line.text[cursor..<hit.range.lowerBound] }
                result += "[\(hit.category.rawValue.uppercased())]"
                cursor = hit.range.upperBound
            }
            return result + line.text[cursor...]
        }
        return page.rows()
            .map { row in row.map { redactedLines[$0] }.joined(separator: "\t") }
            .joined(separator: "\n")
    }
}
