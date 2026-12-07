import CoreGraphics
import Foundation

/// What kind of sensitive information a finding covers.
public enum RedactionCategory: String, CaseIterable, Sendable {
    case name, address, bank, contact, id, code, face, manual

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
}

/// A rendered page: every input (PDF page or image) becomes one bitmap.
public struct PageImage {
    public let image: CGImage
    /// Page size in PDF points, used for export.
    public let pointSize: CGSize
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
}

/// A loaded document together with everything that should be blacked out.
public struct RedactionDocument {
    public var pages: [PageImage]
    public var findings: [Finding]
    /// Recognized text per page with the automatic findings replaced by placeholders like `[NAME]`.
    /// It reflects the detection result, not later manual changes to `findings`.
    public var redactedText: [String]

    public init(pages: [PageImage], findings: [Finding], redactedText: [String] = []) {
        self.pages = pages
        self.findings = findings
        self.redactedText = redactedText
    }
}
