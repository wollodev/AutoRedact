import Foundation

public enum Pipeline {
    /// Loads a file, runs OCR and detects sensitive information. Everything runs on this device.
    public static func process(url: URL, useLanguageModel: Bool = true) async throws -> RedactionDocument {
        try await process(inputs: [.file(url)], useLanguageModel: useLanguageModel)
    }

    /// Combines several inputs into one document, in the given order.
    ///
    /// With `useLanguageModel`, the language model built into the system helps to find names where
    /// it is available (see `NameModel`). Without it, detection relies on the rules alone.
    public static func process(inputs: [DocumentInput], useLanguageModel: Bool = true) async throws -> RedactionDocument {
        let pages = try inputs.flatMap { try DocumentLoader.load($0) }
        let lines = try pages.map { try TextRecognizer.recognize($0.image) }

        let detector = Detector()
        var suggestedNames: [[String]?] = []
        if useLanguageModel, NameModel.isAvailable {
            for pageLines in lines {
                let rows = detector.rowsThatMayNameAPerson(on: pageLines)
                suggestedNames.append(rows.isEmpty ? [] : await NameModel.names(in: rows))
            }
        }
        let result = detector.analyze(pages: lines, suggestedNames: suggestedNames)
        let visualFindings = try pages.enumerated().flatMap { index, page in
            try VisualDetector.findings(in: page.image, pageIndex: index)
        }
        return RedactionDocument(pages: pages, findings: result.findings + visualFindings, redactedText: result.redactedText)
    }
}
