import Foundation

/// How far the analysis of a document has come.
public struct PipelineProgress: Sendable {
    public enum Step: Sendable, Equatable {
        case loading
        case readingText(page: Int, of: Int)
        case askingModel(page: Int, of: Int)
        case lookingAtImages(page: Int, of: Int)
    }

    public let step: Step
    /// From 0 to 1.
    public let fraction: Double
}

public enum Pipeline {
    /// Loads a file, runs OCR and detects sensitive information. Everything runs on this device.
    public static func process(url: URL, method: DetectionMethod = .standard,
                               progress: (@Sendable (PipelineProgress) -> Void)? = nil) async throws -> RedactionDocument {
        try await process(inputs: [.file(url)], method: method, progress: progress)
    }

    /// Combines several inputs into one document, in the given order.
    ///
    /// `method` chooses which model supports the rules in finding personal information. If it is not
    /// available on this device, the other model steps in, and without any model the rules work alone.
    public static func process(inputs: [DocumentInput], method: DetectionMethod = .standard,
                               progress: (@Sendable (PipelineProgress) -> Void)? = nil) async throws -> RedactionDocument {
        progress?(PipelineProgress(step: .loading, fraction: 0))
        var pages = try inputs.flatMap { try DocumentLoader.load($0) }
        let pageCount = pages.count

        var source = DetectionMethod.usable(preferring: method)
        // Rough shares of the time per page: reading text takes longest, except for the system's language model.
        let modelShare = source == .systemModel ? 3.0 : source == .trainedModel ? 0.1 : 0
        let imageShare = 0.3
        let total = max(Double(pageCount) * (1 + modelShare + imageShare), 1)
        var done = 0.0
        func report(_ step: PipelineProgress.Step) {
            progress?(PipelineProgress(step: step, fraction: min(done / total, 1)))
        }

        // Page by page: the bitmap of a page only exists while its text is read and its picture is
        // looked at. Keeping the bitmaps of all pages would cost about 15 MB per page.
        var lines: [[TextLine]] = []
        var words: [[TextWord]] = []
        var visualFindings: [Finding] = []
        for (index, page) in pages.enumerated() {
            report(.readingText(page: index + 1, of: pageCount))
            try autoreleasepool {
                guard let image = page.makeImage() else { throw LoadError.unreadable }
                let pageLines = try TextRecognizer.recognize(image)
                lines.append(pageLines)
                let pageWords = pageLines.flatMap(\.words)
                words.append(pageWords)
                if let ownText = page.ownText { pages[index].selectableText = TextLayer.visible(ownText(), read: pageWords) }
                done += 1
                report(.lookingAtImages(page: index + 1, of: pageCount))
                visualFindings += VisualDetector.findings(in: image, pageIndex: index)
                visualFindings += SignatureDetector.findings(in: image, lines: pageLines, pageIndex: index)
                done += imageShare
            }
        }

        let detector = Detector()
        var suggestions: [[Suggestion]?] = []
        if source == .systemModel { SystemModel.prepare() }
        for (index, pageLines) in lines.enumerated() {
            guard let model = source else {
                suggestions.append(nil)
                continue
            }
            report(.askingModel(page: index + 1, of: pageCount))
            var answer = await model.suggestions(on: pageLines, detector: detector)
            if answer == nil, model == .systemModel {
                // The language model refused the page or took too long. The own model takes over for the
                // rest of the document, so the user is not kept waiting page after page.
                source = .trainedModel
                answer = await DetectionMethod.trainedModel.suggestions(on: pageLines, detector: detector)
            }
            suggestions.append(answer)
            done += modelShare
        }
        let result = detector.analyze(pages: lines, suggestions: suggestions)

        return RedactionDocument(pages: pages, findings: result.findings + visualFindings, redactedText: result.redactedText,
                                 words: words)
    }
}
