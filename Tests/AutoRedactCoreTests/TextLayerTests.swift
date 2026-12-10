@testable import AutoRedactCore
import CoreText
import PDFKit
import XCTest

final class TextLayerTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    /// A PDF with one page of real text: three lines, 60 points from the left, the first 700 points up.
    private func letter(rotation: Int = 0, cropBox: CGRect? = nil) throws -> URL {
        let url = folder.appendingPathComponent("letter.pdf")
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let pdf = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &box, nil))
        pdf.beginPDFPage(nil)
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        for (index, text) in ["Invoice 4711 of 14.01.2026", "Mr Maximilian Bergmann, 12 Garden Road", "Amount due: 375,40 EUR"].enumerated() {
            pdf.textPosition = CGPoint(x: 60, y: 700 - CGFloat(index) * 30)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(
                string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])), pdf)
        }
        pdf.endPDFPage()
        pdf.closePDF()
        if rotation != 0 || cropBox != nil {
            let document = try XCTUnwrap(PDFDocument(url: url)), page = try XCTUnwrap(document.page(at: 0))
            page.rotation = rotation
            if let cropBox { page.setBounds(cropBox, for: .cropBox) }
            XCTAssertTrue(document.write(to: url))
        }
        return url
    }

    /// The page of the letter with all of its own text selectable, as if text recognition had read every word.
    private func page(of url: URL) throws -> PageImage {
        var page = try XCTUnwrap(DocumentLoader.load(url: url).first)
        page.selectableText = try XCTUnwrap(page.ownText)()
        return page
    }

    private func word(_ text: String, on page: PageImage) throws -> TextWord {
        try XCTUnwrap(page.selectableText.first { $0.text == text }, "\(text) is not among \(page.selectableText.map(\.text))")
    }

    private func text(ofExported document: RedactionDocument, keepsText: Bool = true) throws -> String {
        let url = folder.appendingPathComponent("redacted.pdf")
        try Exporter.exportPDF(document, to: url, keepsText: keepsText)
        return try XCTUnwrap(PDFDocument(url: url)?.page(at: 0)).string ?? ""
    }

    func testPageOfAPDFKnowsItsWords() throws {
        let page = try page(of: letter())
        XCTAssertEqual(page.selectableText.map(\.text).prefix(4), ["Invoice", "4711", "of", "14.01.2026"])
        // "Invoice" starts 60 points from the left, and its baseline is 700 points up.
        let rect = try word("Invoice", on: page).rect
        XCTAssertEqual(rect.minX * 595, 60, accuracy: 1)
        XCTAssertTrue((rect.minY * 842...rect.maxY * 842).contains(842 - 705), "\(rect)")
        XCTAssertLessThan(rect.height * 842, 20)
    }

    func testWordsStandWhereThePageShowsThem() throws {
        // Cut to its crop box: the page starts 40 points further right and 100 points further up.
        let cropped = try page(of: letter(cropBox: CGRect(x: 40, y: 100, width: 500, height: 700)))
        XCTAssertEqual(try word("Invoice", on: cropped).rect.minX * 500, 20, accuracy: 1)
        XCTAssertEqual(try word("Invoice", on: cropped).rect.midY * 700, 700 - (704 - 100), accuracy: 6)

        // Turned by a quarter: the lines run from top to bottom, along the right edge of the page.
        let turned = try DocumentLoader.load(url: letter(rotation: 90))[0]
        let rect = try XCTUnwrap(turned.ownText?().first { $0.text == "Invoice" }).rect
        XCTAssertGreaterThan(rect.height * 595, rect.width * 842)
        XCTAssertEqual(rect.midX * 842, 704, accuracy: 6)
        XCTAssertEqual(rect.minY * 595, 60, accuracy: 1)
    }

    func testImageHasNoTextOfItsOwn() throws {
        let context = try XCTUnwrap(DocumentLoader.bitmapContext(width: 200, height: 300))
        let url = folder.appendingPathComponent("page.png")
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        XCTAssertNil(try DocumentLoader.load(url: url)[0].ownText)
    }

    func testExportedPDFKeepsTheTextThatIsNotRedacted() throws {
        let page = try page(of: letter())
        let name = try word("Maximilian", on: page).rect.union(try word("Bergmann,", on: page).rect)
        let document = RedactionDocument(pages: [page], findings: [Finding(pageIndex: 0, rect: Finding.padded(name), category: .name, text: "Maximilian Bergmann")])

        let text = try text(ofExported: document)
        for kept in ["Invoice 4711 of 14.01.2026", "Mr", "12 Garden Road", "Amount due: 375,40 EUR"] {
            XCTAssertTrue(text.contains(kept), "\(kept) is missing in: \(text)")
        }
        XCTAssertFalse(text.contains("Maximilian"), text)
        XCTAssertFalse(text.contains("Bergmann"), text)

        // The text stands where it stands in the picture.
        let exported = try XCTUnwrap(PDFDocument(url: folder.appendingPathComponent("redacted.pdf"))?.page(at: 0))
        let range = (try XCTUnwrap(exported.string) as NSString).range(of: "Garden")
        let box = try XCTUnwrap(exported.selection(for: range)).bounds(for: exported)
        let original = try word("Garden", on: page).rect
        XCTAssertEqual(box.minX, original.minX * 595, accuracy: 1)
        XCTAssertEqual(box.width, original.width * 595, accuracy: 1)
        XCTAssertEqual(box.midY, (1 - original.midY) * 842, accuracy: 2)
    }

    func testSwitchedOffFindingLeavesItsTextSelectable() throws {
        let page = try page(of: letter())
        var finding = Finding(pageIndex: 0, word: try word("Maximilian", on: page))
        finding.enabled = false
        XCTAssertTrue(try text(ofExported: RedactionDocument(pages: [page], findings: [finding])).contains("Maximilian"))
    }

    func testTextIsNotPainted() throws {
        let document = RedactionDocument(pages: [try page(of: letter())], findings: [])
        func pixels(keepsText: Bool) throws -> Data {
            let url = folder.appendingPathComponent("painted.pdf")
            try Exporter.exportPDF(document, to: url, keepsText: keepsText)
            let image = try XCTUnwrap(DocumentLoader.load(url: url)[0].makeImage())
            return try XCTUnwrap(image.dataProvider?.data) as Data
        }
        XCTAssertEqual(try pixels(keepsText: true), try pixels(keepsText: false))
    }

    func testExportWithoutTextIsAPictureOnly() throws {
        let document = RedactionDocument(pages: [try page(of: letter())], findings: [])
        XCTAssertEqual(try text(ofExported: document, keepsText: false).trimmingCharacters(in: .whitespacesAndNewlines), "")
    }

    func testTextNobodySeesIsNotKept() {
        func word(_ text: String, x: CGFloat, y: CGFloat = 0.1) -> TextWord {
            TextWord(text: text, rect: CGRect(x: x, y: y, width: 0.1, height: 0.02))
        }
        let read = [word("Invoice", x: 0.1), word("4711", x: 0.25), word("Müller-Lüdenscheidt", x: 0.4)]
        let own = [
            word("Invoice", x: 0.1), word("4711", x: 0.25),
            word("Muller-Lüdenscheidt,", x: 0.4),  // read with other accents and without the comma
            word("Bergmann", x: 0.1, y: 0.5),       // where the page shows nothing
            word("Bergmann", x: 0.1),               // where the page shows another word
            word("4712", x: 0.25),                  // a short word has to be read exactly
        ]
        XCTAssertEqual(TextLayer.visible(own, read: read).map(\.text), ["Invoice", "4711", "Muller-Lüdenscheidt,"])
    }

    func testOneWrongLetterInFiveIsAccepted() {
        func distance(_ word: String, _ text: String) -> Int {
            TextLayer.distance(of: TextLayer.folded(word), toPartOf: TextLayer.folded(text))
        }
        XCTAssertEqual(distance("DE89", "DE89 3704 0044"), 0)
        XCTAssertEqual(distance("Straße", "Musterstraße 12"), 0)
        XCTAssertEqual(distance("Rechnung", "Rechnunq Nr."), 1)
        XCTAssertEqual(distance("Bergmann", "Invoice"), 7)
        XCTAssertEqual(distance("Bergmann", ""), 8)
    }

    func testBoxThatOnlyTouchesAWordDoesNotHideIt() {
        let word = CGRect(x: 100, y: 100, width: 50, height: 12)
        XCTAssertTrue(TextLayer.hides(CGRect(x: 90, y: 98, width: 30, height: 16), word))    // its first letters
        XCTAssertTrue(TextLayer.hides(CGRect(x: 120, y: 104, width: 5, height: 4), word))    // one letter in the middle
        XCTAssertFalse(TextLayer.hides(CGRect(x: 60, y: 98, width: 41, height: 16), word))   // the word before it, with its margin
        XCTAssertFalse(TextLayer.hides(CGRect(x: 90, y: 110, width: 80, height: 14), word))  // the line above, with its margin
        XCTAssertFalse(TextLayer.hides(CGRect(x: 200, y: 100, width: 50, height: 12), word))
    }
}
