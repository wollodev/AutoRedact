import CoreGraphics
import Foundation

/// What kind of sensitive information a finding covers.
public enum RedactionCategory: String, CaseIterable, Sendable {
    case name, address, bank, contact, id, code, face, signature, manual

    /// Localized display name. Translations live in the app bundle; the fallback is English.
    public var title: String {
        switch self {
        case .name: return NSLocalizedString("Names", tableName: "Core", comment: "Redaction category")
        case .address: return NSLocalizedString("Addresses", tableName: "Core", comment: "Redaction category")
        case .bank: return NSLocalizedString("Bank details", tableName: "Core", comment: "Redaction category")
        case .contact: return NSLocalizedString("Contact", tableName: "Core", comment: "Redaction category")
        case .id: return NSLocalizedString("Numbers & IDs", tableName: "Core", comment: "Redaction category")
        case .code: return NSLocalizedString("QR & barcodes", tableName: "Core", comment: "Redaction category")
        case .face: return NSLocalizedString("Faces", tableName: "Core", comment: "Redaction category")
        case .signature: return NSLocalizedString("Signatures", tableName: "Core", comment: "Redaction category")
        case .manual: return NSLocalizedString("Manual", tableName: "Core", comment: "Redaction category")
        }
    }
}

/// Something a model proposes to redact: a piece of text as it stands in the document, and what kind
/// of information it is. The detector checks every suggestion before it becomes a finding.
public struct Suggestion: Hashable, Sendable {
    public let text: String
    public let category: RedactionCategory

    public init(_ text: String, _ category: RedactionCategory) {
        self.text = text
        self.category = category
    }
}

/// One area to black out. `rect` is normalized (0...1) with the origin at the top left of the page.
public struct Finding: Identifiable {
    public let id = UUID()
    public var pageIndex: Int
    public var rect: CGRect
    public var category: RedactionCategory
    public var text: String
    public var enabled = true

    public init(pageIndex: Int, rect: CGRect, category: RedactionCategory, text: String) {
        self.pageIndex = pageIndex
        self.rect = rect
        self.category = category
        self.text = text
    }

    /// The box of a piece of text, enlarged a little on every side so that no edge of a letter shows.
    public static func padded(_ box: CGRect) -> CGRect {
        let padding = box.height * 0.12
        return box.insetBy(dx: -padding, dy: -padding)
    }

    /// A redaction of one word that the user picked on the page.
    public init(pageIndex: Int, word: TextWord) {
        self.init(pageIndex: pageIndex, rect: Finding.padded(word.rect), category: .manual, text: word.text)
    }
}

/// One page of a document: a PDF page or an image.
///
/// A page does not hold its bitmap. A full page at 200 dpi is about 15 MB of pixels, so keeping every
/// page of a document in memory adds up quickly. The bitmap is made when it is needed (to read the
/// text, to show the page, to export it) and released afterwards.
public struct PageImage {
    /// Page size in PDF points, used for export.
    public let pointSize: CGSize
    /// The size of the full bitmap in pixels.
    public let pixelWidth: Int, pixelHeight: Int
    private let render: (_ maxPixelSize: Int?) -> CGImage?
    /// Reads the words of the page's own text, for a page of a PDF that has text.
    let ownText: (() -> [TextWord])?
    /// The words that stay text in the exported PDF, so they can be selected, copied and searched
    /// there. They are the page's own text as far as it can be seen on the page (see `TextLayer`).
    /// Empty for images and scans. They are not redacted: the export leaves out what a black box covers.
    public var selectableText: [TextWord] = []

    public init(pointSize: CGSize, pixelWidth: Int, pixelHeight: Int, ownText: (() -> [TextWord])? = nil,
                render: @escaping (_ maxPixelSize: Int?) -> CGImage?) {
        self.pointSize = pointSize
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.ownText = ownText
        self.render = render
    }

    /// Makes the page's bitmap afresh. Pass `maxPixelSize` for a smaller one whose longer side is at
    /// most that many pixels, for example to show the page on screen. Do not keep it longer than needed.
    public func makeImage(maxPixelSize: Int? = nil) -> CGImage? {
        render(maxPixelSize)
    }
}

/// One recognized line of text. `rect` is normalized with a top-left origin.
public struct TextLine {
    public let text: String
    public let rect: CGRect
    let boxProvider: ((Range<String.Index>) -> CGRect?)?

    public init(text: String, rect: CGRect, boxProvider: ((Range<String.Index>) -> CGRect?)? = nil) {
        self.text = text
        self.rect = rect
        self.boxProvider = boxProvider
    }

    /// Box of a part of the line. Falls back to a proportional estimate.
    public func box(for range: Range<String.Index>) -> CGRect {
        if let box = boxProvider?(range) { return box }
        let total = CGFloat(max(text.count, 1))
        let start = CGFloat(text.distance(from: text.startIndex, to: range.lowerBound))
        let length = CGFloat(text.distance(from: range.lowerBound, to: range.upperBound))
        return CGRect(x: rect.minX + rect.width * start / total, y: rect.minY,
                      width: rect.width * length / total, height: rect.height)
    }

    /// The pieces of the line that a reader can pick one by one: its words. A number written in
    /// groups, such as a phone number or an IBAN, is one piece.
    public var words: [TextWord] {
        var ranges: [Range<String.Index>] = []
        for piece in Self.pieces(of: text) {
            if let last = ranges.last, Self.continuesNumber(text[last], with: text[piece]) {
                ranges[ranges.count - 1] = last.lowerBound..<piece.upperBound
            } else {
                ranges.append(piece)
            }
        }
        return ranges.map { TextWord(text: String(text[$0]), rect: box(for: $0)) }
    }

    /// The parts of a text between its spaces.
    static func pieces(of text: String) -> [Range<String.Index>] {
        var pieces: [Range<String.Index>] = []
        var start: String.Index?
        for index in text.indices {
            if text[index].isWhitespace {
                if let from = start { pieces.append(from..<index) }
                start = nil
            } else if start == nil {
                start = index
            }
        }
        if let from = start { pieces.append(from..<text.endIndex) }
        return pieces
    }

    /// Whether two neighbouring pieces are groups of one number, as in "0171 2345678" or
    /// "DE89 3704 0044". Not across a comma or a bracket: "14.01.2026, 10:30" are two things.
    private static func continuesNumber(_ first: Substring, with second: Substring) -> Bool {
        guard first.contains(where: \.isNumber), second.contains(where: \.isNumber),
              let end = first.last, let start = second.first else { return false }
        return !",;:)".contains(end) && start != "("
    }
}

/// A word on a page, or a number written in groups, and where it stands. `rect` is normalized with
/// a top-left origin.
public struct TextWord: Sendable {
    public let text: String
    public let rect: CGRect

    public init(text: String, rect: CGRect) {
        self.text = text
        self.rect = rect
    }
}

/// A loaded document together with everything that should be blacked out.
public struct RedactionDocument {
    public var pages: [PageImage]
    public var findings: [Finding]
    /// Recognized text per page with the automatic findings replaced by placeholders like `[NAME]`.
    /// It reflects the detection result, not later manual changes to `findings`.
    public var redactedText: [String]
    /// The words of every page as they stand in the original, for redacting one with a click.
    /// They are not redacted: never hand them to anything that must not see the original.
    public var words: [[TextWord]]

    public init(pages: [PageImage], findings: [Finding], redactedText: [String] = [], words: [[TextWord]] = []) {
        self.pages = pages
        self.findings = findings
        self.redactedText = redactedText
        self.words = words
    }
}
