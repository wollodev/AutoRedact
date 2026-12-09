@testable import AutoRedactCore
import XCTest

final class SignatureDetectorTests: XCTestCase {
    private let width = 1240, height = 1754

    /// A page that is drawn piece by piece. Positions are in pixels with the origin at the top left.
    private final class Page {
        let context: CGContext
        let width: Int, height: Int
        var lines: [TextLine] = []

        init(width: Int, height: Int) {
            self.width = width
            self.height = height
            context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            // Draw with the origin at the top left, like the positions in these tests.
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
        }

        /// A line of printed text: one small block per letter, and the line as text recognition would report it.
        func print(_ text: String, x: CGFloat, y: CGFloat, letterHeight: CGFloat = 20) {
            context.setFillColor(CGColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1))
            let advance = letterHeight * 0.6
            for (index, character) in text.enumerated() where !character.isWhitespace {
                context.fill(CGRect(x: x + CGFloat(index) * advance, y: y, width: advance * 0.7, height: letterHeight))
            }
            let rect = CGRect(x: x, y: y - 2, width: CGFloat(text.count) * advance, height: letterHeight + 4)
            lines.append(TextLine(text: text, rect: CGRect(x: rect.minX / CGFloat(width), y: rect.minY / CGFloat(height),
                                                           width: rect.width / CGFloat(width), height: rect.height / CGFloat(height))))
        }

        /// A signature in blue ink: loops and a long stroke underneath. Returns the box of its strokes.
        @discardableResult
        func sign(x: CGFloat, y: CGFloat, scale: CGFloat = 1) -> CGRect {
            func point(_ px: CGFloat, _ py: CGFloat) -> CGPoint { CGPoint(x: x + px * scale, y: y + py * scale) }
            let path = CGMutablePath()
            path.move(to: point(0, 60))
            path.addCurve(to: point(40, 5), control1: point(10, 20), control2: point(25, 0))
            path.addCurve(to: point(55, 90), control1: point(60, 20), control2: point(30, 95))
            path.addCurve(to: point(110, 30), control1: point(80, 85), control2: point(90, 20))
            path.addCurve(to: point(140, 70), control1: point(130, 40), control2: point(120, 75))
            path.addCurve(to: point(190, 35), control1: point(160, 65), control2: point(170, 30))
            path.addCurve(to: point(230, 65), control1: point(210, 40), control2: point(205, 70))
            path.addCurve(to: point(300, 40), control1: point(255, 60), control2: point(270, 25))
            path.move(to: point(20, 75))
            path.addCurve(to: point(290, 80), control1: point(120, 60), control2: point(200, 95))
            stroke(path)
            return path.boundingBoxOfPath
        }

        func stroke(_ path: CGPath, lineWidth: CGFloat = 2.5) {
            context.setStrokeColor(CGColor(red: 0.05, green: 0.1, blue: 0.45, alpha: 1))
            context.setLineWidth(lineWidth)
            context.setLineCap(.round)
            context.addPath(path)
            context.strokePath()
        }

        func fill(_ rect: CGRect) {
            context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            context.fill(rect)
        }

        /// The normalized boxes of the signatures that are found.
        func signatures() throws -> [CGRect] {
            let image = try XCTUnwrap(context.makeImage())
            return SignatureDetector.findings(in: image, lines: lines, pageIndex: 0).map(\.rect)
        }

        func normalized(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX / CGFloat(width), y: rect.minY / CGFloat(height), width: rect.width / CGFloat(width), height: rect.height / CGFloat(height))
        }
    }

    /// A letter: some text, the closing, room for the signature, and the printed name.
    private func letter() -> Page {
        let page = Page(width: width, height: height)
        for row in 0..<6 { page.print("anbei erhalten Sie die Abrechnung für das vergangene Jahr wie besprochen", x: 120, y: 300 + CGFloat(row) * 34) }
        page.print("Mit freundlichen Grüßen", x: 120, y: 560)
        page.print("Sabine Krämer", x: 120, y: 720)
        return page
    }

    func testSignatureUnderTheClosingOfALetter() throws {
        let page = letter()
        let strokes = page.sign(x: 130, y: 600)
        let found = try page.signatures()

        XCTAssertEqual(found.count, 1)
        let box = try XCTUnwrap(found.first)
        XCTAssertTrue(box.contains(page.normalized(strokes).insetBy(dx: 0.004, dy: 0.004)), "\(box) does not cover \(page.normalized(strokes))")
        XCTAssertFalse(box.intersects(page.lines[6].rect), "The closing itself stays readable.")
        XCTAssertFalse(box.intersects(page.lines[7].rect), "The printed name is a matter for the text rules.")
    }

    func testSignatureOnALineWithALabel() throws {
        let page = Page(width: width, height: height)
        for row in 0..<4 { page.print("Der Mieter bestätigt die Übergabe der Wohnung in ordnungsgemäßem Zustand", x: 120, y: 300 + CGFloat(row) * 34) }
        // Two lines to sign on. Only the right one is signed.
        page.fill(CGRect(x: 120, y: 700, width: 400, height: 2))
        page.fill(CGRect(x: 700, y: 700, width: 400, height: 2))
        page.print("Ort, Datum", x: 120, y: 712, letterHeight: 16)
        page.print("Unterschrift Mieter", x: 700, y: 712, letterHeight: 16)
        let strokes = page.sign(x: 730, y: 612)
        let found = try page.signatures()

        XCTAssertEqual(found.count, 1)
        XCTAssertTrue(try XCTUnwrap(found.first).contains(page.normalized(strokes).insetBy(dx: 0.004, dy: 0.004)))
    }

    func testAFormThatNobodySignedHasNoSignature() throws {
        let page = letter()
        page.fill(CGRect(x: 120, y: 900, width: 400, height: 2))
        page.print("Unterschrift", x: 120, y: 912, letterHeight: 16)
        XCTAssertEqual(try page.signatures(), [])
    }

    func testStrokesWithoutAPlaceToSignAreNoSignature() throws {
        // The same strokes far from the closing and from any word about signing: a logo, or the curve of a chart.
        let page = letter()
        page.sign(x: 700, y: 1200)
        XCTAssertEqual(try page.signatures(), [])
    }

    func testPrintedTextNextToTheLabelIsNoSignature() throws {
        let page = Page(width: width, height: height)
        page.print("Unterschrift des Kontoinhabers", x: 120, y: 500)
        page.print("BITTE IN BLOCKSCHRIFT", x: 120, y: 440, letterHeight: 44)
        page.print("Dieses Feld bitte nicht beschriften", x: 120, y: 540)
        XCTAssertEqual(try page.signatures(), [])
    }

    func testWordsThatAskForASignature() {
        let strokes = CGRect(x: 200, y: 500, width: 300, height: 80)
        func asks(_ text: String, at rect: CGRect) -> Bool {
            let line = TextLine(text: text, rect: CGRect(x: rect.minX / 1240, y: rect.minY / 1754, width: rect.width / 1240, height: rect.height / 1754))
            return SignatureDetector.asksForSignature(line, at: strokes, textHeight: 24, width: 1240, height: 1754)
        }
        let below = CGRect(x: 200, y: 600, width: 250, height: 24), above = CGRect(x: 200, y: 420, width: 300, height: 24)

        for word in ["Unterschrift Mieter", "Ort, Datum, Unterschrift", "Signature of bearer", "Signed:", "Firma del titular", "Handtekening", "Lu et approuvé"] {
            XCTAssertTrue(asks(word, at: below), word)
        }
        for closing in ["Mit freundlichen Grüßen", "Freundliche Grüsse", "Kind regards,", "Yours sincerely", "Cordialement", "Atentamente", "Distinti saluti", "Met vriendelijke groet"] {
            XCTAssertTrue(asks(closing, at: above), closing)
            XCTAssertFalse(asks(closing, at: below), "\(closing): the signature follows the closing, it does not stand above it.")
        }
        XCTAssertFalse(asks("Rechnungsbetrag 375,40 EUR", at: below))
        XCTAssertFalse(asks("Firmament", at: below))
        XCTAssertFalse(asks("Unterschrift", at: CGRect(x: 200, y: 1200, width: 250, height: 24)), "Too far away.")
    }
}
