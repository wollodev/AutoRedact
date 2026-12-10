import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public enum LoadError: LocalizedError {
    case unsupported, unreadable, locked

    public var errorDescription: String? {
        switch self {
        case .unsupported:
            return NSLocalizedString("This file format is not supported. Please choose a PDF or an image.", tableName: "Core", comment: "Error")
        case .unreadable:
            return NSLocalizedString("The file could not be read.", tableName: "Core", comment: "Error")
        case .locked:
            return NSLocalizedString("The PDF is password-protected.", tableName: "Core", comment: "Error")
        }
    }
}

/// Something that can be turned into pages: a PDF or image file, or encoded image data (photo, camera scan).
public enum DocumentInput {
    case file(URL)
    case imageData(Data)
}

/// Turns PDFs and images into pages. The bitmaps are made later, page by page (see `PageImage`).
public enum DocumentLoader {
    static let maxPixels: CGFloat = 3600
    static let dpi: CGFloat = 200

    public static func load(url: URL) throws -> [PageImage] {
        try load(.file(url))
    }

    public static func load(_ input: DocumentInput) throws -> [PageImage] {
        switch input {
        case .file(let url):
            guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { throw LoadError.unsupported }
            if type.conforms(to: .pdf) { return try loadPDF(url) }
            if type.conforms(to: .image) { return try loadImage(CGImageSourceCreateWithURL(url as CFURL, nil)) }
            throw LoadError.unsupported
        case .imageData(let data):
            return try loadImage(CGImageSourceCreateWithData(data as CFData, nil))
        }
    }

    static func loadPDF(_ url: URL) throws -> [PageImage] {
        guard let document = PDFDocument(url: url) else { throw LoadError.unreadable }
        if document.isLocked { throw LoadError.locked }
        let source = PDFSource(document: document)
        var pages: [PageImage] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            var size = page.bounds(for: .cropBox).size
            if page.rotation % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
            guard size.width > 0, size.height > 0 else { continue }
            let scale = min(dpi / 72, maxPixels / max(size.width, size.height))
            pages.append(PageImage(pointSize: size, pixelWidth: Int((size.width * scale).rounded()), pixelHeight: Int((size.height * scale).rounded()),
                                   ownText: { source.words(page: index, size: size) }) { maxPixelSize in
                let scale = min(scale, maxPixelSize.map { CGFloat($0) / max(size.width, size.height) } ?? scale)
                return source.render(page: index, size: size, scale: scale)
            })
        }
        if pages.isEmpty { throw LoadError.unreadable }
        return pages
    }

    static func loadImage(_ source: CGImageSource?) throws -> [PageImage] {
        guard let source else { throw LoadError.unreadable }
        var pages: [PageImage] = []
        for index in 0..<CGImageSourceGetCount(source) {
            // Only the size is read here; the pixels are decoded when the page is asked for its bitmap.
            guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                  var width = properties[kCGImagePropertyPixelWidth] as? Int, var height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0 else { continue }
            // EXIF orientations 5 to 8 turn the picture on its side.
            if let orientation = properties[kCGImagePropertyOrientation] as? Int, orientation >= 5 { swap(&width, &height) }
            let shrink = min(1, maxPixels / CGFloat(max(width, height)))
            width = Int((CGFloat(width) * shrink).rounded()); height = Int((CGFloat(height) * shrink).rounded())
            // Fit the longer side to A4 length.
            let pointScale = 842 / CGFloat(max(width, height))
            let longerSide = max(width, height)
            pages.append(PageImage(pointSize: CGSize(width: CGFloat(width) * pointScale, height: CGFloat(height) * pointScale),
                                   pixelWidth: width, pixelHeight: height) { maxPixelSize in
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true, // applies EXIF rotation
                    kCGImageSourceThumbnailMaxPixelSize: min(longerSide, maxPixelSize ?? longerSide),
                    kCGImageSourceShouldCache: false,
                ]
                return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
            })
        }
        if pages.isEmpty { throw LoadError.unreadable }
        return pages
    }

    static func bitmapContext(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    }
}

/// An open PDF that draws its pages on request. PDFKit must not draw from two threads at once.
private final class PDFSource: @unchecked Sendable {
    private let document: PDFDocument
    private let lock = NSLock()

    init(document: PDFDocument) {
        self.document = document
    }

    func render(page index: Int, size: CGSize, scale: CGFloat) -> CGImage? {
        lock.lock(); defer { lock.unlock() }
        let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
        guard let page = document.page(at: index), let context = DocumentLoader.bitmapContext(width: width, height: height) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: context)
        return context.makeImage()
    }

    /// The words of a page's own text and where they stand, normalized with a top-left origin.
    func words(page index: Int, size: CGSize) -> [TextWord] {
        lock.lock(); defer { lock.unlock() }
        guard let page = document.page(at: index), let text = page.string else { return [] }
        // From the page's own coordinates to the page as it is drawn: turned, and cut to its crop box.
        let transform = page.transform(for: .cropBox)
        return TextLine.pieces(of: text).compactMap { piece in
            // A selection, not `characterBounds(at:)`: that one miscounts after every line break.
            guard let selection = page.selection(for: NSRange(piece, in: text)) else { return nil }
            let box = selection.bounds(for: page).applying(transform)
            let rect = CGRect(x: box.minX / size.width, y: 1 - box.maxY / size.height,
                              width: box.width / size.width, height: box.height / size.height)
            guard rect.width > 0, rect.height > 0, CGRect(x: 0, y: 0, width: 1, height: 1).contains(rect) else { return nil }
            return TextWord(text: String(text[piece]), rect: rect)
        }
    }
}
