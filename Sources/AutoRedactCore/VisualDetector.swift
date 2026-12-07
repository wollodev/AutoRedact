import CoreGraphics
import Foundation
import Vision

/// Finds sensitive things that are not text: machine-readable codes and faces.
///
/// A payment QR code repeats the name, address and IBAN that the text rules black out, and the photo
/// on an ID card identifies its holder. Both are found with the system's on-device Vision models.
public enum VisualDetector {
    /// The areas to black out on one page image.
    ///
    /// Codes and faces are looked for separately, and a search that fails finds nothing instead of
    /// stopping the analysis: where a model cannot run (as in the iOS simulator), the text is still redacted.
    public static func findings(in image: CGImage, pageIndex: Int) -> [Finding] {
        let codes = VNDetectBarcodesRequest()
        let faces = VNDetectFaceRectanglesRequest()
        #if os(macOS) || targetEnvironment(simulator)
        TextRecognizer.avoidNeuralEngine(codes)
        TextRecognizer.avoidNeuralEngine(faces)
        #endif
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([codes])
        try? handler.perform([faces])

        let codeFindings = (codes.results ?? [])
            .filter { isSensitive(symbology: $0.symbology, payload: $0.payloadStringValue) }
            .map { code in
                let box = TextRecognizer.flip(code.boundingBox)
                return Finding(pageIndex: pageIndex, rect: clamp(box.insetBy(dx: -box.width * 0.06, dy: -box.height * 0.06)),
                               category: .code, text: title(of: code.symbology))
            }
        let faceFindings = (faces.results ?? [])
            .filter { $0.confidence >= minimumFaceConfidence }
            .map { face in
                Finding(pageIndex: pageIndex, rect: headBox(aroundFace: TextRecognizer.flip(face.boundingBox)),
                        category: .face, text: NSLocalizedString("Face", tableName: "Core", comment: "Finding"))
            }
        return codeFindings + faceFindings
    }

    /// Small portrait photos in a scan score around 0.7; a missed face is worse than a needless box.
    private static let minimumFaceConfidence: VNConfidence = 0.5

    /// Whether a code should be blacked out. Product barcodes and plain links to a website say nothing
    /// about a person; everything else may carry payment details, a customer number or an ID.
    static func isSensitive(symbology: VNBarcodeSymbology, payload: String?) -> Bool {
        if [.ean8, .ean13, .upce].contains(symbology) { return false }
        if let payload, isPlainWebLink(payload) { return false }
        return true
    }

    /// A link without a query and without digits in its path, such as "https://example.com/help".
    /// Personal links usually carry a number or token.
    static func isPlainWebLink(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URLComponents(string: text), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), url.host?.isEmpty == false else { return false }
        return url.query == nil && url.fragment == nil && !url.path.contains(where: \.isNumber)
    }

    /// Vision reports the face from eyebrows to chin. The box is widened to cover hair and ears as well.
    static func headBox(aroundFace face: CGRect) -> CGRect {
        clamp(CGRect(x: face.minX - face.width * 0.2, y: face.minY - face.height * 0.35,
                     width: face.width * 1.4, height: face.height * 1.5))
    }

    private static func title(of symbology: VNBarcodeSymbology) -> String {
        return [.qr, .microQR].contains(symbology)
            ? NSLocalizedString("QR code", tableName: "Core", comment: "Finding")
            : NSLocalizedString("Barcode", tableName: "Core", comment: "Finding")
    }

    private static func clamp(_ rect: CGRect) -> CGRect {
        rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
}
