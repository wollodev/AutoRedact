@testable import AutoRedactCore
import XCTest

/// Measures the detector against the labelled sample documents in `Corpus/`.
///
/// Run `swift test --filter CorpusTests` to see the scores, what was missed and what was redacted
/// without need. The format of the documents is described in CONTRIBUTING.md.
final class CorpusTests: XCTestCase {
    func testDetectionQuality() throws {
        let documents = try CorpusDocument.loadAll()
        XCTAssertGreaterThanOrEqual(documents.count, 63)
        let model = try XCTUnwrap(TrainedModel.bundled, "The name model is missing from the package resources.")

        // Measured the way every device can run it: rules plus AutoRedact's own model.
        var report = CorpusReport()
        let detector = Detector()
        for document in documents {
            var page = document.page
            page.suggestions = page.lines.flatMap { model.suggestions(in: $0.text) }
            report.add(document, hits: detector.hits(on: [page])[0])
        }
        print(report.summary)

        // Guards against regressions. Raise the limits when the detector improves.
        XCTAssertGreaterThanOrEqual(report.total.recall, 0.90, "The detector misses more than before.")
        XCTAssertGreaterThanOrEqual(report.total.precision, 0.96, "The detector redacts more than before without need.")
    }

    /// The rules for everything but names are measured on their own, so a weaker name model cannot hide a broken rule.
    func testRulesForAddressesBankContactAndNumbers() throws {
        var report = CorpusReport()
        let detector = Detector()
        for document in try CorpusDocument.loadAll() {
            var page = document.page
            page.suggestions = []
            report.add(document, hits: detector.hits(on: [page])[0])
        }
        for category in [RedactionCategory.address, .bank, .contact, .id] {
            let score = report.score(for: category)
            print(String(format: "%@: found %.1f %%, needed %.1f %%", category.rawValue, score.recall * 100, score.precision * 100))
            XCTAssertGreaterThanOrEqual(score.precision, 0.97, "\(category.rawValue)")
        }
        XCTAssertGreaterThanOrEqual(report.score(for: .bank).recall, 0.95)
        XCTAssertGreaterThanOrEqual(report.score(for: .contact).recall, 0.95)
    }

    func testMarkupIsParsed() throws {
        let cell = try CorpusCell(markup: "Herr {name:Max Muster}, Tel. {contact?:030 123}")
        XCTAssertEqual(cell.text, "Herr Max Muster, Tel. 030 123")
        XCTAssertEqual(cell.spans.map(\.category), [.name, .contact])
        XCTAssertEqual(cell.spans.map(\.isOptional), [false, true])
        XCTAssertEqual(cell.spans.map { cell.text(in: $0.offsets) }, ["Max Muster", "030 123"])
    }
}

// MARK: - Documents

/// A part of a cell that is sensitive (`{name:…}`) or may be redacted without harm (`{name?:…}`).
struct CorpusSpan {
    let offsets: Range<Int>
    let category: RedactionCategory
    let isOptional: Bool
}

/// One piece of text as OCR would return it, with the markup removed.
struct CorpusCell {
    private(set) var text = ""
    private(set) var spans: [CorpusSpan] = []

    init(markup: String) throws {
        var rest = Substring(markup)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}"),
              let colon = rest[open..<close].firstIndex(of: ":") {
            text += rest[..<open]
            var label = String(rest[rest.index(after: open)..<colon])
            let isOptional = label.hasSuffix("?")
            if isOptional { label.removeLast() }
            guard let category = RedactionCategory(rawValue: label) else { throw CorpusError.unknownCategory(label) }
            let start = text.count
            text += rest[rest.index(after: colon)..<close]
            spans.append(CorpusSpan(offsets: start..<text.count, category: category, isOptional: isOptional))
            rest = rest[rest.index(after: close)...]
        }
        text += rest
    }

    func text(in offsets: Range<Int>) -> String {
        String(Array(text)[offsets])
    }
}

enum CorpusError: Error {
    case missingFolder
    case unknownCategory(String)
}

struct CorpusDocument {
    let language: String
    /// The part of the file name after the language, such as "bills-and-letters".
    let group: String
    let title: String
    let cells: [CorpusCell]
    let page: TextPage

    /// Reads every file in the corpus folder. The name starts with the language (`de-….txt`) and
    /// a line starting with `#` begins a new document.
    static func loadAll() throws -> [CorpusDocument] {
        guard let folder = Bundle.module.url(forResource: "Corpus", withExtension: nil) else { throw CorpusError.missingFolder }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "txt" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        return try files.flatMap { file -> [CorpusDocument] in
            let name = file.deletingPathExtension().lastPathComponent
            let language = String(name.prefix(2)), group = String(name.dropFirst(3))
            var documents: [CorpusDocument] = []
            var title: String?
            var rows: [String] = []
            func finish() throws {
                if let title, !rows.isEmpty { documents.append(try CorpusDocument(language: language, group: group, title: title, rows: rows)) }
                rows = []
            }
            for line in try String(contentsOf: file, encoding: .utf8).components(separatedBy: .newlines) {
                if line.hasPrefix("#") {
                    try finish()
                    title = line.dropFirst().trimmingCharacters(in: .whitespaces)
                } else if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                    rows.append(line)
                }
            }
            try finish()
            return documents
        }
    }

    /// Lays the rows out like a page: one row below the other, the cells of a row side by side.
    init(language: String, group: String, title: String, rows: [String]) throws {
        self.language = language
        self.group = group
        self.title = title
        var cells: [CorpusCell] = []
        var lines: [TextLine] = []
        for (rowIndex, row) in rows.enumerated() {
            let rowCells = try row.components(separatedBy: " | ").map(CorpusCell.init(markup:))
            let cellWidth = 0.9 / Double(rowCells.count)
            for (column, cell) in rowCells.enumerated() {
                cells.append(cell)
                lines.append(TextLine(text: cell.text, rect: CGRect(x: 0.05 + cellWidth * Double(column), y: 0.03 + 0.022 * Double(rowIndex),
                                                                    width: cellWidth - 0.02, height: 0.014)))
            }
        }
        self.cells = cells
        page = TextPage(lines: lines)
    }
}

// MARK: - Scoring

/// Counts letters and digits, so a half-redacted name counts as half found. Spaces and punctuation are ignored.
struct CorpusScore {
    var expected = 0, found = 0
    var redacted = 0, justified = 0

    /// The share of the sensitive characters that was redacted.
    var recall: Double { expected == 0 ? 1 : Double(found) / Double(expected) }
    /// The share of the redacted characters that was sensitive or at least harmless to redact.
    var precision: Double { redacted == 0 ? 1 : Double(justified) / Double(redacted) }
}

struct CorpusReport {
    private(set) var total = CorpusScore()
    private var byLanguage: [String: CorpusScore] = [:]
    private var byCategory: [RedactionCategory: CorpusScore] = [:]
    private(set) var pageCount = 0

    func score(for category: RedactionCategory) -> CorpusScore { byCategory[category] ?? CorpusScore() }
    private var missed: [String] = []
    private var needless: [String] = []

    mutating func add(_ document: CorpusDocument, hits: PageHits) {
        pageCount += 1
        for (index, cell) in document.cells.enumerated() {
            let characters = Array(cell.text)
            var sensitive = [RedactionCategory?](repeating: nil, count: characters.count)
            var harmless = [Bool](repeating: false, count: characters.count)
            for span in cell.spans {
                for offset in span.offsets {
                    if span.isOptional { harmless[offset] = true } else { sensitive[offset] = span.category }
                }
            }
            var redacted = [RedactionCategory?](repeating: nil, count: characters.count)
            let cellHits = hits.hits(inLine: index).map { hit -> (offsets: Range<Int>, category: RedactionCategory) in
                let start = cell.text.distance(from: cell.text.startIndex, to: hit.range.lowerBound)
                let end = cell.text.distance(from: cell.text.startIndex, to: hit.range.upperBound)
                return (start..<end, hit.category)
            }
            for hit in cellHits { for offset in hit.offsets { redacted[offset] = hit.category } }

            for offset in characters.indices where characters[offset].isLetter || characters[offset].isNumber {
                if let category = sensitive[offset] {
                    count(document, category) { $0.expected += 1; if redacted[offset] != nil { $0.found += 1 } }
                }
                if let category = redacted[offset] {
                    let isJustified = sensitive[offset] != nil || harmless[offset]
                    count(document, category) { $0.redacted += 1; if isJustified { $0.justified += 1 } }
                }
            }

            let place = "\(document.language) · \(document.title)"
            for span in cell.spans where !span.isOptional && span.offsets.contains(where: { redacted[$0] == nil && (characters[$0].isLetter || characters[$0].isNumber) }) {
                missed.append("\(place): \(span.category.rawValue) “\(cell.text(in: span.offsets))” in “\(cell.text)”")
            }
            for hit in cellHits where hit.offsets.contains(where: { sensitive[$0] == nil && !harmless[$0] && (characters[$0].isLetter || characters[$0].isNumber) }) {
                needless.append("\(place): \(hit.category.rawValue) “\(cell.text(in: hit.offsets))” in “\(cell.text)”")
            }
        }
    }

    private mutating func count(_ document: CorpusDocument, _ category: RedactionCategory, _ change: (inout CorpusScore) -> Void) {
        change(&total)
        change(&byLanguage[document.language, default: CorpusScore()])
        change(&byCategory[category, default: CorpusScore()])
    }

    var summary: String {
        func row(_ name: String, _ score: CorpusScore) -> String {
            let found = String(format: "%5.1f %%", score.recall * 100)
            let needed = String(format: "%5.1f %%", score.precision * 100)
            return "  \(name.padding(toLength: 10, withPad: " ", startingAt: 0)) \(found)   \(needed)"
        }
        var lines = ["", "Detection quality on the sample corpus", "             found     needed"]
        lines += byLanguage.keys.sorted().map { row($0, byLanguage[$0]!) }
        lines.append("")
        lines += RedactionCategory.allCases.compactMap { category in byCategory[category].map { row(category.rawValue, $0) } }
        lines.append("")
        lines.append(row("total", total))
        lines.append("")
        lines.append("Missed (\(missed.count)):")
        lines += missed.map { "  " + $0 }
        lines.append("Redacted without need (\(needless.count)):")
        lines += needless.map { "  " + $0 }
        return lines.joined(separator: "\n") + "\n"
    }
}
