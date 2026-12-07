import CoreML
import Foundation
import NaturalLanguage

/// AutoRedact's own small model for finding names of people. It was trained on generated example
/// lines in all supported languages (see `Training/`) and ships inside the app.
public final class TrainedNameModel {
    /// The label the model gives to every piece of a person's name.
    public static let nameLabel = "NAME"

    /// The model that ships with AutoRedact, or nil if its files are missing next to the program.
    public static let bundled: TrainedNameModel? = {
        guard let url = bundledModelURL else { return nil }
        return try? TrainedNameModel(compiledModelAt: url)
    }()

    private let model: NLModel
    private let lock = NSLock()

    /// Loads a compiled model (`.mlmodelc`).
    public init(compiledModelAt url: URL) throws {
        model = try NLModel(contentsOf: url)
    }

    /// The names of people in one line of text, as they are written there.
    public func names(in line: String) -> [String] {
        nameRanges(in: line).map { String(line[$0]) }
    }

    /// Where the names stand in a line. Neighbouring name pieces form one name; two single pieces
    /// around a comma do too, as in "Mustermann, Max".
    public func nameRanges(in line: String) -> [Range<String.Index>] {
        let tokens = NameTokenizer.tokens(in: line)
        guard !tokens.isEmpty else { return [] }
        lock.lock()
        let labels = model.predictedLabels(forTokens: tokens.map { String(line[$0]) })
        lock.unlock()
        guard labels.count == tokens.count else { return [] }

        // Runs of neighbouring name pieces, as token positions.
        var runs: [ClosedRange<Int>] = []
        for index in tokens.indices where labels[index] == Self.nameLabel {
            if let last = runs.last, last.upperBound == index - 1 {
                runs[runs.count - 1] = last.lowerBound...index
            } else {
                runs.append(index...index)
            }
        }
        var names: [Range<String.Index>] = []
        var index = 0
        while index < runs.count {
            var run = runs[index]
            if index + 1 < runs.count, run.count == 1, runs[index + 1].count == 1,
               runs[index + 1].lowerBound == run.upperBound + 2, line[tokens[run.upperBound + 1]] == "," {
                run = run.lowerBound...runs[index + 1].upperBound
                index += 1
            }
            // The full stop after a name at the end of a sentence is not part of it; after an initial it is.
            var end = tokens[run.upperBound].upperBound
            let last = line[tokens[run.upperBound]]
            if last.hasSuffix("."), last.count > 2 { end = line.index(before: end) }
            names.append(tokens[run.lowerBound].lowerBound..<end)
            index += 1
        }
        return names
    }

    /// The resource bundle sits next to the app's resources, the command-line tools or the tests.
    private static var bundledModelURL: URL? {
        let folders = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle.main.executableURL?.deletingLastPathComponent()]
            + Bundle.allBundles.map { $0.bundleURL.deletingLastPathComponent() }
        for folder in folders.compactMap({ $0 }) {
            for resources in ["AutoRedact_AutoRedactCore.bundle", "AutoRedact_AutoRedactCore.bundle/Contents/Resources", "AutoRedact_AutoRedactCore.resources"] {
                let url = folder.appendingPathComponent(resources).appendingPathComponent("AutoRedactNames.mlmodelc")
                if FileManager.default.fileExists(atPath: url.path) { return url }
            }
        }
        return nil
    }
}
