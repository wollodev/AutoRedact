@testable import AutoRedactCore
import CoreImage
import XCTest

final class VisualDetectorTests: XCTestCase {
    /// A white page with one QR code. Returns the image and the normalized box of the code (top-left origin).
    private func page(withCode payload: String) throws -> (image: CGImage, codeBox: CGRect) {
        let generator = try XCTUnwrap(CIFilter(name: "CIQRCodeGenerator"))
        generator.setValue(Data(payload.utf8), forKey: "inputMessage")
        let code = try XCTUnwrap(generator.outputImage).transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let codeImage = try XCTUnwrap(CIContext().createCGImage(code, from: code.extent))

        let width = 1240, height = 1754
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .none
        let box = CGRect(x: 800, y: 200, width: codeImage.width, height: codeImage.height)
        context.draw(codeImage, in: box)
        let normalized = CGRect(x: box.minX / CGFloat(width), y: 1 - box.maxY / CGFloat(height),
                                width: box.width / CGFloat(width), height: box.height / CGFloat(height))
        return (try XCTUnwrap(context.makeImage()), normalized)
    }

    func testPaymentCodeIsRedacted() throws {
        let payment = "BCD\n002\n1\nSCT\nCOBADEFFXXX\nMaximilian Bergmann\nDE89370400440532013000\nEUR375.40"
        let page = try page(withCode: payment)
        let findings = try VisualDetector.findings(in: page.image, pageIndex: 3)

        XCTAssertEqual(findings.count, 1)
        XCTAssertEqual(findings.first?.category, .code)
        XCTAssertEqual(findings.first?.pageIndex, 3)
        // The box covers the code's modules; the white margin around them is part of `codeBox`.
        let rect = try XCTUnwrap(findings.first?.rect)
        XCTAssertTrue(rect.contains(page.codeBox.insetBy(dx: page.codeBox.width * 0.1, dy: page.codeBox.height * 0.1)),
                      "\(rect) does not cover \(page.codeBox)")
        XCTAssertFalse(findings.contains { $0.text.contains("Bergmann") }, "The payload must not leak into the finding.")
    }

    func testLinkToAWebsiteIsKept() throws {
        let page = try page(withCode: "https://www.example.com/help")
        XCTAssertTrue(try VisualDetector.findings(in: page.image, pageIndex: 0).isEmpty)
    }

    func testWhichCodesAreSensitive() {
        XCTAssertFalse(VisualDetector.isSensitive(symbology: .ean13, payload: "4006381333931"))
        XCTAssertFalse(VisualDetector.isSensitive(symbology: .qr, payload: "https://example.com"))
        XCTAssertFalse(VisualDetector.isSensitive(symbology: .qr, payload: " http://www.example.com/kontakt/ "))
        XCTAssertTrue(VisualDetector.isSensitive(symbology: .qr, payload: "https://example.com/invoice/88214"))
        XCTAssertTrue(VisualDetector.isSensitive(symbology: .qr, payload: "https://example.com/pay?customer=abc"))
        XCTAssertTrue(VisualDetector.isSensitive(symbology: .qr, payload: "SPC\n0200\n1\nCH9300762011623852957"))
        XCTAssertTrue(VisualDetector.isSensitive(symbology: .code128, payload: "KD-4711-0815"))
        XCTAssertTrue(VisualDetector.isSensitive(symbology: .pdf417, payload: nil))
    }

    func testHeadBoxIsLargerThanTheFaceAndStaysOnThePage() {
        let face = CGRect(x: 0.4, y: 0.3, width: 0.2, height: 0.2)
        let head = VisualDetector.headBox(aroundFace: face)
        XCTAssertTrue(head.contains(face))
        XCTAssertGreaterThan(face.minY - head.minY, head.maxY - face.maxY, "More room above the face, for the hair.")

        let atTheEdge = VisualDetector.headBox(aroundFace: CGRect(x: 0.9, y: 0, width: 0.1, height: 0.1))
        XCTAssertTrue(CGRect(x: 0, y: 0, width: 1, height: 1).contains(atTheEdge))
    }
}
