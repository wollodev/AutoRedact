import Foundation

/// How far the analysis of a document has come.
public struct PipelineProgress: Sendable {
    public enum Step: Sendable, Equatable {
        case loading
        case readingText(page: Int, of: Int)
        case findingNames(page: Int, of: Int)
        case lookingAtImages(page: Int, of: Int)
    }

    public let step: Step
    /// From 0 to 1.
    public let fraction: Double
}

public enum Pipeline {
    /// Loads a file, runs OCR and detects sensitive information. Everything runs on this device.
    public static func process(url: URL, names: NameDetection = .best,
                               progress: (@Sendable (PipelineProgress) -> Void)? = nil) async throws -> RedactionDocument {
        try await process(inputs: [.file(url)], names: names, progress: progress)
    }

    /// Combines several inputs into one document, in the given order.
    ///
    /// `names` chooses what helps the rules to find names of people. A choice that is not available
    /// on this device falls back to the rules alone.
    public static func process(inputs: [DocumentInput], names: NameDetection = .best,
                               progress: (@Sendable (PipelineProgress) -> Void)? = nil) async throws -> RedactionDocument {
        progress?(PipelineProgress(step: .loading, fraction: 0))
        let pages = try inputs.flatMap { try DocumentLoader.load($0) }
        let pageCount = pages.count

        // Rough shares of the time per page: reading text takes longest, except for the system's language model.
        let nameShare = names == .systemModel ? 1.5 : names == .trainedModel ? 0.1 : 0
        let imageShare = 0.3
        let total = max(Double(pageCount) * (1 + nameShare + imageShare), 1)
        var done = 0.0
        func report(_ step: PipelineProgress.Step) {
            progress?(PipelineProgress(step: step, fraction: min(done / total, 1)))
        }

        var lines: [[TextLine]] = []
        for (index, page) in pages.enumerated() {
            report(.readingText(page: index + 1, of: pageCount))
            lines.append(try TextRecognizer.recognize(page.image))
            done += 1
        }

        let detector = Detector()
        var suggestedNames: [[String]?] = []
        // A choice that does not work on this device leaves the names to the rules.
        let source = names.isAvailable ? names : .rules
        for (index, pageLines) in lines.enumerated() {
            if source != .rules { report(.findingNames(page: index + 1, of: pageCount)) }
            suggestedNames.append(await source.names(on: pageLines, detector: detector))
            done += nameShare
        }
        let result = detector.analyze(pages: lines, suggestedNames: suggestedNames)

        var visualFindings: [Finding] = []
        for (index, page) in pages.enumerated() {
            report(.lookingAtImages(page: index + 1, of: pageCount))
            visualFindings += try VisualDetector.findings(in: page.image, pageIndex: index)
            done += imageShare
        }
        return RedactionDocument(pages: pages, findings: result.findings + visualFindings, redactedText: result.redactedText)
    }
}
