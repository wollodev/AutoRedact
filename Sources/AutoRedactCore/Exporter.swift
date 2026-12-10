import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ExportError: LocalizedError {
    case failed
    public var errorDescription: String? { NSLocalizedString("The export failed.", tableName: "Core", comment: "Error") }
}

public enum Exporter {
    /// Burns the black boxes into the page bitmap, so nothing remains underneath.
    public static func redactedImage(_ page: PageImage, rects: [CGRect]) -> CGImage? {
        guard let image = page.makeImage() else { return nil }
        let w = image.width, h = image.height
        guard let ctx = DocumentLoader.bitmapContext(width: w, height: h) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        for r in rects {
            ctx.fill(CGRect(x: r.minX * CGFloat(w), y: (1 - r.maxY) * CGFloat(h),
                            width: r.width * CGFloat(w), height: r.height * CGFloat(h)).insetBy(dx: -1, dy: -1))
        }
        return ctx.makeImage()
    }

    /// Writes a new PDF made of flattened page images. Nothing of the original file is carried over:
    /// not its metadata, and nothing that lies under a black box.
    ///
    /// - Parameter keepsText: Whether the text of a PDF that has text is written on top of the page
    ///   images, invisibly, so that it can still be selected, copied and searched. Only the words
    ///   that are not blacked out, see `PageImage.selectableText`. Without it, and for images and
    ///   scans, the pages are pictures only.
    public static func exportPDF(_ document: RedactionDocument, to url: URL, keepsText: Bool = true) throws {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let pdf = CGContext(consumer: consumer, mediaBox: nil, nil) else { throw ExportError.failed }

        for (index, page) in document.pages.enumerated() {
            let rects = document.findings.filter { $0.pageIndex == index && $0.enabled }.map(\.rect)
            // One page at a time: its bitmaps are released before the next page is made.
            let isDrawn: Bool = autoreleasepool {
                guard let burned = redactedImage(page, rects: rects), let jpeg = jpegImage(burned) else { return false }
                var box = CGRect(origin: .zero, size: page.pointSize)
                let boxData = Data(bytes: &box, count: MemoryLayout<CGRect>.size)
                pdf.beginPDFPage([kCGPDFContextMediaBox: boxData] as CFDictionary)
                pdf.draw(jpeg, in: box)
                if keepsText { TextLayer.draw(page.selectableText, except: rects, in: pdf, box: box) }
                pdf.endPDFPage()
                return true
            }
            if !isDrawn { throw ExportError.failed }
        }
        pdf.closePDF()
        try (data as Data).write(to: url, options: .atomic)
    }

    /// One redacted page as JPEG data, scaled down so its longer side is at most `maxPixelSize`.
    public static func redactedJPEG(_ document: RedactionDocument, page index: Int, maxPixelSize: Int = 1600) -> Data? {
        let page = document.pages[index]
        let rects = document.findings.filter { $0.pageIndex == index && $0.enabled }.map(\.rect)
        guard let burned = redactedImage(page, rects: rects) else { return nil }
        let scale = min(1, CGFloat(maxPixelSize) / CGFloat(max(burned.width, burned.height)))
        let width = Int(CGFloat(burned.width) * scale), height = Int(CGFloat(burned.height) * scale)
        guard let ctx = DocumentLoader.bitmapContext(width: width, height: height) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(burned, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage().flatMap { jpegData($0, quality: 0.75) }
    }

    private static func jpegData(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    /// JPEG-backed image, so the PDF embeds compressed data instead of raw pixels.
    private static func jpegImage(_ image: CGImage) -> CGImage? {
        guard let data = jpegData(image, quality: 0.85), let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
