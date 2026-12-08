import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Crops a photo of a page to the page and straightens it, as a document scanner does.
///
/// The page is found with the system's on-device document detection in Vision and straightened with
/// Core Image. A picture in which no page stands out from its surroundings (a screenshot, a flat
/// scan, a page that fills the frame) is left as it is: leaving a bit of table around a page costs
/// nothing, cutting into a page loses text.
public enum DocumentCropper {
    /// The corners of a page in a picture, in pixels with the origin at the bottom left, as Vision
    /// and Core Image count.
    struct Corners: Equatable {
        var topLeft, topRight, bottomRight, bottomLeft: CGPoint
    }

    /// Photos are cropped at this size at most (longer side). That is a 12-megapixel photo in full,
    /// and it limits the memory a larger one needs to about 50 MB while it is cropped.
    static let maxPixels = 4032

    /// The detection reports about 1 for a page it found and 0 for a picture without one.
    private static let minimumConfidence: VNConfidence = 0.8
    /// A smaller part of the picture is more likely something lying next to the subject than the page.
    private static let minimumAreaShare: CGFloat = 0.1
    /// A page whose corners are this close to the corners of the picture (as a share of its width and
    /// height) fills the picture already.
    private static let fullFrameTolerance: CGFloat = 0.03

    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// The input with a photographed page cropped and straightened, or the input itself if there is
    /// nothing to crop. PDFs and images with several frames are never changed.
    public static func cropped(_ input: DocumentInput) -> DocumentInput {
        switch input {
        case .file(let url):
            guard let type = UTType(filenameExtension: url.pathExtension.lowercased()), type.conforms(to: .image),
                  let data = crop(CGImageSourceCreateWithURL(url as CFURL, nil)) else { return input }
            return .imageData(data)
        case .imageData(let data):
            return crop(CGImageSourceCreateWithData(data as CFData, nil)).map(DocumentInput.imageData) ?? input
        }
    }

    /// The cropped and straightened page as JPEG data, or nil if the picture should stay as it is.
    static func crop(_ source: CGImageSource?) -> Data? {
        guard let source, CGImageSourceGetCount(source) == 1 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // applies EXIF rotation
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCache: false,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let corners = try? corners(ofPageIn: image) else { return nil }
        return straighten(image, corners: corners)
    }

    /// Where the page is in a picture, or nil if the picture shows none worth cropping to.
    /// Throws if the system's document detection cannot run, as in some virtual machines.
    static func corners(ofPageIn image: CGImage) throws -> Corners? {
        #if targetEnvironment(simulator)
        // The iOS simulator cannot run the detection model properly: asked twice about the same
        // picture it gives two different answers, at times a confident one for a page that is not
        // there. Nothing is cropped in the simulator; try this on a device or on the Mac.
        return nil
        #else
        let request = VNDetectDocumentSegmentationRequest()
        #if os(macOS)
        TextRecognizer.avoidNeuralEngine(request)
        #endif
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        guard let page = request.results?.first, page.confidence >= minimumConfidence else { return nil }
        let normalized = Corners(topLeft: page.topLeft, topRight: page.topRight, bottomRight: page.bottomRight, bottomLeft: page.bottomLeft)
        guard isWorthCropping(normalized) else { return nil }
        let width = CGFloat(image.width), height = CGFloat(image.height)
        func pixels(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x * width, y: point.y * height) }
        return Corners(topLeft: pixels(normalized.topLeft), topRight: pixels(normalized.topRight),
                       bottomRight: pixels(normalized.bottomRight), bottomLeft: pixels(normalized.bottomLeft))
        #endif
    }

    /// Whether corners given as shares of the picture (0 to 1, origin at the bottom left) describe a
    /// page with something around it: a proper four-sided shape, large enough to be the subject of
    /// the picture, and not the whole picture anyway.
    static func isWorthCropping(_ corners: Corners) -> Bool {
        let points = [corners.topLeft, corners.topRight, corners.bottomRight, corners.bottomLeft]
        // Going around the page clockwise, every corner must turn the same way. The turns at two
        // opposite corners add up to twice the area.
        let turns = points.indices.map { index -> CGFloat in
            let a = points[index], b = points[(index + 1) % 4], c = points[(index + 2) % 4]
            return (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
        }
        guard turns.allSatisfy({ $0 < 0 }) else { return false }
        let area = -(turns[0] + turns[2]) / 2
        guard area >= minimumAreaShare else { return false }
        let frame = [CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 1), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 0)]
        let fillsTheFrame = zip(points, frame).allSatisfy { point, corner in
            abs(point.x - corner.x) <= fullFrameTolerance && abs(point.y - corner.y) <= fullFrameTolerance
        }
        return !fillsTheFrame
    }

    /// Cuts the page out of the picture and pulls it into a rectangle, as if photographed from straight above.
    static func straighten(_ image: CGImage, corners: Corners) -> Data? {
        let filter = CIFilter(name: "CIPerspectiveCorrection")
        filter?.setValue(CIImage(cgImage: image), forKey: kCIInputImageKey)
        filter?.setValue(CIVector(cgPoint: corners.topLeft), forKey: "inputTopLeft")
        filter?.setValue(CIVector(cgPoint: corners.topRight), forKey: "inputTopRight")
        filter?.setValue(CIVector(cgPoint: corners.bottomRight), forKey: "inputBottomRight")
        filter?.setValue(CIVector(cgPoint: corners.bottomLeft), forKey: "inputBottomLeft")
        guard let page = filter?.outputImage, !page.extent.isEmpty, !page.extent.isInfinite else { return nil }
        // JPEG stores color or gray; a picture in another model (indexed, CMYK) is written as sRGB.
        let colorSpace = image.colorSpace.flatMap { [.rgb, .monochrome].contains($0.model) ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        return context.jpegRepresentation(of: page, colorSpace: colorSpace,
                                          options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.9])
    }
}
