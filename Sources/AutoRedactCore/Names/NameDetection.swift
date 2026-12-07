import Foundation

/// What finds the names of people that the fixed rules do not catch.
public enum NameDetection: String, CaseIterable, Sendable {
    /// Rules only: titles, greetings, labels and address blocks. Fastest, and misses most names in running text.
    case rules
    /// AutoRedact's own small model, which ships with the app (see `TrainedNameModel`).
    case trainedModel
    /// The language model built into the system with Apple Intelligence (see `SystemNameModel`).
    case systemModel

    /// Whether this choice works on this device right now.
    public var isAvailable: Bool {
        switch self {
        case .rules: return true
        case .trainedModel: return TrainedNameModel.bundled != nil
        case .systemModel: return SystemNameModel.isAvailable
        }
    }

    /// The choice that finds most on this device.
    public static var best: NameDetection {
        [.systemModel, .trainedModel].first(where: \.isAvailable) ?? .rules
    }

    /// The names of people on a page. Empty with rules only; nil when a model that should have
    /// answered could not, which lets the system's small name tagger step in.
    func names(on lines: [TextLine], detector: Detector) async -> [String]? {
        switch self {
        case .rules:
            return []
        case .trainedModel:
            return TrainedNameModel.bundled.map { model in lines.flatMap { model.names(in: $0.text) } }
        case .systemModel:
            let rows = detector.rowsThatMayNameAPerson(on: lines)
            if rows.isEmpty { return [] }
            // The language model sometimes refuses a page or takes too long. The own model then steps in.
            if let names = await SystemNameModel.names(in: rows) { return names }
            return await NameDetection.trainedModel.names(on: lines, detector: detector)
        }
    }
}
