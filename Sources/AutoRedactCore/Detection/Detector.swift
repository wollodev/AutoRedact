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
            // Bank labels first: an account number often looks like a phone number, and the label knows better.
            LabeledValueDetector.bankNumbers(lexicon),
            LabeledValueDetector.bankCodes(lexicon),
            PatternDetector(lexicon: lexicon),
            LabeledValueDetector.numbers(lexicon),
            LabeledValueDetector.phoneNumbers(lexicon),
            LabeledValueDetector.birthDates(lexicon),
            SplitIBANDetector(),
            ShortPostcodeDetector(lexicon: lexicon),
            NamePhraseDetector(lexicon: lexicon),
            AddressBlockNameDetector(lexicon: lexicon),
            SuggestionDetector(lexicon: lexicon),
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
    /// `suggestions` holds, per page, what a model proposes to redact (see `DetectionMethod`); leave it
    /// out, or pass nil for a page, where no model was asked.
    public func analyze(pages: [[TextLine]], suggestions: [[Suggestion]?] = []) -> (findings: [Finding], redactedText: [String]) {
        let pages = pages.enumerated().map { index, lines in
            TextPage(lines: lines, suggestions: index < suggestions.count ? suggestions[index] : nil)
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

    /// The rows of a page on which a full name could stand, as text for a language model. A model that
    /// only reads these is fast and stays focused. Empty when no row qualifies.
    public func rowsThatMayNameAPerson(on lines: [TextLine]) -> String {
        let page = TextPage(lines: lines)
        return page.rows()
            .map { row in row.map { page.lines[$0].text }.joined(separator: "\t") }
            .filter { NameCandidate.mayContainFullName($0, lexicon: lexicon) }
            .joined(separator: "\n")
    }

    /// The rows of a page with a number, code or e-mail address that no rule explains: not redacted,
    /// and not an amount, quantity or date. These are the rows worth a second look by a language model.
    public func rowsWithUnexplainedNumbers(on lines: [TextLine]) -> String {
        let page = TextPage(lines: lines, suggestions: [])
        let hits = self.hits(on: [page])[0]
        // At least four digits in a row, but not a year.
        let numberOrCode = #"[\p{L}\d]*\d{4,}[\p{L}\d]*|@"#
        let isOpen = page.lines.enumerated().map { index, line -> Bool in
            let explained = hits.hits(inLine: index).map(\.range) + lexicon.datesAndAmounts(in: line.text)
            return Regex.matches(numberOrCode, in: line.text).contains { candidate in
                !Regex.isMatch(#"^(?:19|20)\d{2}$"#, String(line.text[candidate])) && !explained.contains { $0.overlaps(candidate) }
            }
        }
        return page.rows()
            .filter { row in row.contains { isOpen[$0] } }
            .map { row in row.map { page.lines[$0].text }.joined(separator: "\t") }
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
