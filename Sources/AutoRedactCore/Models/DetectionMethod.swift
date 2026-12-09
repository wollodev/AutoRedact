import Foundation

/// Which model supports the fixed rules in finding personal information.
public enum DetectionMethod: String, CaseIterable, Sendable {
    /// The language model built into the system with Apple Intelligence (see `SystemModel`). Finds
    /// more, and takes a few seconds per page.
    case systemModel
    /// AutoRedact's own small model, which ships with the app (see `TrainedModel`). Fast, works on
    /// every device, and finds less.
    case trainedModel

    /// Whether this choice works on this device right now.
    public var isAvailable: Bool {
        switch self {
        case .trainedModel: return TrainedModel.bundled != nil
        case .systemModel: return SystemModel.isAvailable
        }
    }

    /// The method used unless the caller chooses another: AutoRedact's own model, which is fast and
    /// works on every device.
    public static let standard = DetectionMethod.trainedModel

    /// The model that does the work when `preferred` is asked for: that one if it works on this
    /// device, otherwise the other one. So where Apple Intelligence is not supported, switched off or
    /// still downloading, AutoRedact's own model steps in. Nil if neither works.
    public static func usable(preferring preferred: DetectionMethod,
                              isAvailable: (DetectionMethod) -> Bool = { $0.isAvailable }) -> DetectionMethod? {
        ([preferred] + allCases).first(where: isAvailable)
    }

    /// What the method proposes to redact on a page. Nil when the model could not answer: it refused
    /// the text, took too long or is missing.
    func suggestions(on lines: [TextLine], detector: Detector) async -> [Suggestion]? {
        switch self {
        case .trainedModel:
            return TrainedModel.bundled.map { model in lines.flatMap { model.suggestions(in: $0.text) } }
        case .systemModel:
            // Two focused questions instead of one about everything: the model answers them better and faster.
            // It only sees the rows a question is about.
            var suggestions: [Suggestion] = []
            let nameRows = detector.rowsThatMayNameAPerson(on: lines)
            if !nameRows.isEmpty {
                guard let names = await SystemModel.names(in: nameRows) else { return nil }
                suggestions += names
            }
            let numberRows = detector.rowsWithUnexplainedNumbers(on: lines)
            if !numberRows.isEmpty {
                guard let details = await SystemModel.details(in: numberRows) else { return nil }
                suggestions += details
            }
            return suggestions
        }
    }
}
