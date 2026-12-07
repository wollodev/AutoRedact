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

/// Turns PDFs and images into page bitmaps.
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
        guard let doc = PDFDocument(url: url) else { throw LoadError.unreadable }
        if doc.isLocked { throw LoadError.locked }
        var pages: [PageImage] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            var size = page.bounds(for: .cropBox).size
            if page.rotation % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
            guard size.width > 0, size.height > 0 else { continue }
            let scale = min(dpi / 72, maxPixels / max(size.width, size.height))
            let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
            guard let ctx = bitmapContext(width: width, height: height) else { throw LoadError.unreadable }
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            ctx.scaleBy(x: scale, y: scale)
            page.draw(with: .cropBox, to: ctx)
            guard let image = ctx.makeImage() else { throw LoadError.unreadable }
            pages.append(PageImage(image: image, pointSize: size))
        }
        if pages.isEmpty { throw LoadError.unreadable }
        return pages
    }

    static func loadImage(_ source: CGImageSource?) throws -> [PageImage] {
        guard let source else { throw LoadError.unreadable }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // applies EXIF rotation
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        var pages: [PageImage] = []
        for i in 0..<CGImageSourceGetCount(source) {
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, i, options as CFDictionary) else { continue }
            // Fit the longer side to A4 length.
            let scale = 842 / CGFloat(max(image.width, image.height))
            pages.append(PageImage(image: image,
                                   pointSize: CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)))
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
