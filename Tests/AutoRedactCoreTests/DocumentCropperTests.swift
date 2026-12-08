@testable import AutoRedactCore
import CoreImage
import ImageIO
import XCTest

final class DocumentCropperTests: XCTestCase {
    private let context = CIContext()
    private let pageSize = CGSize(width: 1240, height: 1754)

    /// A white sheet with a few lines of "text".
    private func page() throws -> CIImage {
        let width = Int(pageSize.width), height = Int(pageSize.height)
        let bitmap = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        bitmap.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        bitmap.fill(CGRect(x: 0, y: 0, width: width, height: height))
        bitmap.setFillColor(CGColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 1))
        for line in 0..<30 {
            bitmap.fill(CGRect(x: 150, y: 1500 - line * 44, width: line % 5 == 4 ? 520 : 940, height: 14))
        }
        return CIImage(cgImage: try XCTUnwrap(bitmap.makeImage()))
    }

    /// A photo of the page lying on a brown table, taken at an angle. The corners are in pixels with
    /// the origin at the bottom left.
    private func photo(of page: CIImage, corners: DocumentCropper.Corners, size: CGSize = CGSize(width: 1512, height: 2016)) throws -> CGImage {
        let frame = CGRect(origin: .zero, size: size)
        let table = CIImage(color: CIColor(red: 0.4, green: 0.27, blue: 0.17)).cropped(to: frame)
        let placed = page.applyingFilter("CIPerspectiveTransform", parameters: [
            "inputTopLeft": CIVector(cgPoint: corners.topLeft), "inputTopRight": CIVector(cgPoint: corners.topRight),
            "inputBottomRight": CIVector(cgPoint: corners.bottomRight), "inputBottomLeft": CIVector(cgPoint: corners.bottomLeft),
        ])
        return try XCTUnwrap(context.createCGImage(placed.composited(over: table), from: frame))
    }

    private func jpeg(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func decode(_ data: Data) throws -> CGImage {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        return try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    /// The brightness (0 to 1) of a spot of the image, given as shares of its width and height.
    private func brightness(of image: CGImage, at point: CGPoint) throws -> CGFloat {
        var pixel = [UInt8](repeating: 0, count: 4)
        let bitmap = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        bitmap.draw(image, in: CGRect(x: -point.x * CGFloat(image.width), y: -point.y * CGFloat(image.height),
                                      width: CGFloat(image.width), height: CGFloat(image.height)))
        return (CGFloat(pixel[0]) + CGFloat(pixel[1]) + CGFloat(pixel[2])) / 3 / 255
    }

    private let tilted = DocumentCropper.Corners(topLeft: CGPoint(x: 260, y: 1750), topRight: CGPoint(x: 1250, y: 1810),
                                                 bottomRight: CGPoint(x: 1380, y: 310), bottomLeft: CGPoint(x: 150, y: 240))

    /// The system's document detection does not run everywhere (some virtual machines lack what its
    /// model needs). Where it does not, there is nothing to test.
    private func skipUnlessDetectionRuns(on image: CGImage) throws {
        do { _ = try DocumentCropper.corners(ofPageIn: image) } catch {
            throw XCTSkip("Document detection is not available here: \(error.localizedDescription)")
        }
    }

    func testPhotoOfAPageIsCroppedToThePage() throws {
        let photo = try photo(of: page(), corners: tilted)
        try skipUnlessDetectionRuns(on: photo)

        let found = try XCTUnwrap(DocumentCropper.corners(ofPageIn: photo))
        for (found, placed) in [(found.topLeft, tilted.topLeft), (found.topRight, tilted.topRight),
                                (found.bottomRight, tilted.bottomRight), (found.bottomLeft, tilted.bottomLeft)] {
            XCTAssertLessThan(hypot(found.x - placed.x, found.y - placed.y), 40, "\(found) is not at \(placed)")
        }

        guard case .imageData(let data) = DocumentCropper.cropped(.imageData(try jpeg(photo))) else {
            return XCTFail("The photo was not cropped.")
        }
        let cropped = try decode(data)
        XCTAssertLessThan(cropped.width, photo.width)
        XCTAssertLessThan(cropped.height, photo.height)
        // Straightened: the sheet has its own proportions again, and the table is gone from all four corners.
        let proportions = CGFloat(cropped.width) / CGFloat(cropped.height)
        XCTAssertEqual(proportions, pageSize.width / pageSize.height, accuracy: 0.06)
        for corner in [CGPoint(x: 0.03, y: 0.03), CGPoint(x: 0.97, y: 0.03), CGPoint(x: 0.03, y: 0.97), CGPoint(x: 0.97, y: 0.97)] {
            XCTAssertGreaterThan(try brightness(of: cropped, at: corner), 0.85, "Table left at \(corner)")
        }
    }

    func testCroppedPhotoLoadsAsOnePage() throws {
        let photo = try photo(of: page(), corners: tilted)
        try skipUnlessDetectionRuns(on: photo)
        let pages = try DocumentLoader.load(DocumentCropper.cropped(.imageData(try jpeg(photo))))
        XCTAssertEqual(pages.count, 1)
        XCTAssertLessThan(pages[0].pointSize.width, pages[0].pointSize.height)
    }

    func testPageThatFillsThePictureIsLeftAlone() throws {
        let scan = try XCTUnwrap(context.createCGImage(try page(), from: CGRect(origin: .zero, size: pageSize)))
        try skipUnlessDetectionRuns(on: scan)
        XCTAssertNil(try DocumentCropper.corners(ofPageIn: scan))
        let data = try jpeg(scan)
        guard case .imageData(let kept) = DocumentCropper.cropped(.imageData(data)) else { return XCTFail() }
        XCTAssertEqual(kept, data)
    }

    func testPictureWithoutAPageIsLeftAlone() throws {
        let offThePicture = DocumentCropper.Corners(topLeft: CGPoint(x: -30, y: -10), topRight: CGPoint(x: -10, y: -10),
                                                    bottomRight: CGPoint(x: -10, y: -30), bottomLeft: CGPoint(x: -30, y: -30))
        let table = try photo(of: page(), corners: offThePicture)
        try skipUnlessDetectionRuns(on: table)
        XCTAssertNil(try DocumentCropper.corners(ofPageIn: table))
    }

    func testFilesThatAreNotSinglePicturesAreLeftAlone() throws {
        let pdf = URL(fileURLWithPath: "/nonexistent/letter.pdf")
        guard case .file(let kept) = DocumentCropper.cropped(.file(pdf)) else { return XCTFail() }
        XCTAssertEqual(kept, pdf)
        guard case .imageData(let data) = DocumentCropper.cropped(.imageData(Data("not a picture".utf8))) else { return XCTFail() }
        XCTAssertEqual(data, Data("not a picture".utf8))
    }

    func testWhichCornersAreWorthCropping() {
        func corners(_ topLeft: (CGFloat, CGFloat), _ topRight: (CGFloat, CGFloat), _ bottomRight: (CGFloat, CGFloat), _ bottomLeft: (CGFloat, CGFloat)) -> DocumentCropper.Corners {
            DocumentCropper.Corners(topLeft: CGPoint(x: topLeft.0, y: topLeft.1), topRight: CGPoint(x: topRight.0, y: topRight.1),
                                    bottomRight: CGPoint(x: bottomRight.0, y: bottomRight.1), bottomLeft: CGPoint(x: bottomLeft.0, y: bottomLeft.1))
        }
        // A page in the middle of the picture, seen at an angle.
        XCTAssertTrue(DocumentCropper.isWorthCropping(corners((0.16, 0.87), (0.83, 0.9), (0.91, 0.15), (0.11, 0.12))))
        // A page that reaches one edge of the picture still has table on the other sides.
        XCTAssertTrue(DocumentCropper.isWorthCropping(corners((0, 1), (0.7, 1), (0.7, 0), (0, 0))))
        // The whole picture, give or take a few pixels.
        XCTAssertFalse(DocumentCropper.isWorthCropping(corners((0.007, 0.996), (1, 0.996), (1, 0.004), (0.007, 0.004))))
        // Something small in a corner.
        XCTAssertFalse(DocumentCropper.isWorthCropping(corners((0.1, 0.3), (0.3, 0.3), (0.3, 0.1), (0.1, 0.1))))
        // Not a page: two corners swapped, so the outline crosses itself.
        XCTAssertFalse(DocumentCropper.isWorthCropping(corners((0.2, 0.8), (0.8, 0.2), (0.8, 0.8), (0.2, 0.2))))
    }
}
