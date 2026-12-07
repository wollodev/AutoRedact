import CoreML
import Foundation
import NaturalLanguage

/// AutoRedact's own small model for finding personal information. It gives every piece of a line a
/// label: part of a name, an address, a bank detail, a contact detail, a number, or nothing. It was
/// trained on generated example lines in all supported languages (see `Training/`) and ships with the app.
public final class TrainedModel {
    /// The label the model gives to pieces of text that are not sensitive.
    public static let otherLabel = "O"

    /// The label the model gives to the pieces of each kind of information.
    public static func label(for category: RedactionCategory) -> String { category.rawValue.uppercased() }

    private static let categories: [String: RedactionCategory] = Dictionary(
        uniqueKeysWithValues: [RedactionCategory.name, .address, .bank, .contact, .id].map { (label(for: $0), $0) })

    /// The model that ships with AutoRedact, or nil if its files are missing next to the program.
    public static let bundled: TrainedModel? = {
        guard let url = bundledModelURL else { return nil }
        return try? TrainedModel(compiledModelAt: url)
    }()

    private let model: NLModel
    private let lock = NSLock()

    /// Loads a compiled model (`.mlmodelc`).
    public init(compiledModelAt url: URL) throws {
        model = try NLModel(contentsOf: url)
    }

    /// What the model finds in one line of text, as it is written there.
    public func suggestions(in line: String) -> [Suggestion] {
        spans(in: line).map { Suggestion(String(line[$0.range]), $0.category) }
    }

    /// Where the sensitive parts stand in a line. Neighbouring pieces of the same kind form one part;
    /// two single name pieces around a comma do too, as in "Mustermann, Max".
    public func spans(in line: String) -> [(range: Range<String.Index>, category: RedactionCategory)] {
        let tokens = ModelTokenizer.tokens(in: line)
        guard !tokens.isEmpty else { return [] }
        lock.lock()
        let labels = model.predictedLabels(forTokens: tokens.map { String(line[$0]) })
        lock.unlock()
        guard labels.count == tokens.count else { return [] }

        // Runs of neighbouring pieces with the same label, as token positions.
        var runs: [(tokens: ClosedRange<Int>, category: RedactionCategory)] = []
        for index in tokens.indices {
            guard let category = Self.categories[labels[index]] else { continue }
            if let last = runs.last, last.category == category, last.tokens.upperBound == index - 1 {
                runs[runs.count - 1].tokens = last.tokens.lowerBound...index
            } else {
                runs.append((index...index, category))
            }
        }
        var spans: [(range: Range<String.Index>, category: RedactionCategory)] = []
        var index = 0
        while index < runs.count {
            var run = runs[index]
            if run.category == .name, index + 1 < runs.count, runs[index + 1].category == .name,
               run.tokens.count == 1, runs[index + 1].tokens.count == 1,
               runs[index + 1].tokens.lowerBound == run.tokens.upperBound + 2, line[tokens[run.tokens.upperBound + 1]] == "," {
                run.tokens = run.tokens.lowerBound...runs[index + 1].tokens.upperBound
                index += 1
            }
            // The full stop at the end of a sentence is not part of a name or value; after an initial it is.
            var end = tokens[run.tokens.upperBound].upperBound
            let last = line[tokens[run.tokens.upperBound]]
            if last.hasSuffix("."), last.count > 2 { end = line.index(before: end) }
            spans.append((tokens[run.tokens.lowerBound].lowerBound..<end, run.category))
            index += 1
        }
        return spans
    }

    /// The resource bundle sits next to the app's resources, the command-line tools or the tests.
    private static var bundledModelURL: URL? {
        let folders = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle.main.executableURL?.deletingLastPathComponent()]
            + Bundle.allBundles.map { $0.bundleURL.deletingLastPathComponent() }
        for folder in folders.compactMap({ $0 }) {
            for resources in ["AutoRedact_AutoRedactCore.bundle", "AutoRedact_AutoRedactCore.bundle/Contents/Resources", "AutoRedact_AutoRedactCore.resources"] {
                let url = folder.appendingPathComponent(resources).appendingPathComponent("AutoRedactModel.mlmodelc")
                if FileManager.default.fileExists(atPath: url.path) { return url }
            }
        }
        return nil
    }
}
