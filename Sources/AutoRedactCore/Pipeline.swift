import Foundation

public enum Pipeline {
    /// Loads a file, runs OCR and detects sensitive information. Everything runs on this device.
    public static func process(url: URL) throws -> RedactionDocument {
        try process(inputs: [.file(url)])
    }

    /// Combines several inputs into one document, in the given order.
    public static func process(inputs: [DocumentInput]) throws -> RedactionDocument {
        let pages = try inputs.flatMap { try DocumentLoader.load($0) }
        let lines = try pages.map { try TextRecognizer.recognize($0.image) }
        let result = Detector().analyze(pages: lines)
        return RedactionDocument(pages: pages, findings: result.findings, redactedText: result.redactedText)
    }
}
