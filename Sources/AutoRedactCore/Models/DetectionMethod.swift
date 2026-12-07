import Foundation

/// What supports the fixed rules in finding personal information.
public enum DetectionMethod: String, CaseIterable, Sendable {
    /// AutoRedact's own small model, which ships with the app (see `TrainedModel`). The default.
    case trainedModel
    /// Rules only: fixed formats, labels, titles and address blocks. Fastest, and misses what stands in running text.
    case rules
    /// The language model built into the system with Apple Intelligence (see `SystemModel`).
    case systemModel

    /// Whether this choice works on this device right now.
    public var isAvailable: Bool {
        switch self {
        case .rules: return true
        case .trainedModel: return TrainedModel.bundled != nil
        case .systemModel: return SystemModel.isAvailable
        }
    }

    /// The method used unless the user chooses another: AutoRedact's own model, which is fast and works
    /// on every device. Should it be missing, the system's language model or the rules alone.
    public static var standard: DetectionMethod {
        [.trainedModel, .systemModel].first(where: \.isAvailable) ?? .rules
    }

    /// What the method proposes to redact on a page. Empty with rules only. Nil when a model that
    /// should have answered could not: it refused the text, took too long or is missing.
    func suggestions(on lines: [TextLine], detector: Detector) async -> [Suggestion]? {
        switch self {
        case .rules:
            return []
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
