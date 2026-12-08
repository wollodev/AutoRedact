import AutoRedactCore
import CoreML
import CreateML
import Foundation
import NaturalLanguage

// Usage: swift run -c release train-model [crf|bert] [lines per language] [output folder] [--show-misses]
//
// Generates example lines from the templates and name lists in Data/, trains a word tagger on
// them with Create ML and writes AutoRedactModel.mlmodel plus the compiled AutoRedactModel.mlmodelc.

let arguments = Array(CommandLine.arguments.dropFirst())
let algorithmName = arguments.first ?? "crf"
let linesPerLanguage = arguments.count > 1 ? Int(arguments[1]) ?? 20000 : 20000
let packageFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let outputFolder = arguments.count > 2 && !arguments[2].hasPrefix("--") ? URL(fileURLWithPath: arguments[2]) : packageFolder.appendingPathComponent("Output")

let algorithm: MLWordTagger.ModelAlgorithmType
// The embedding needs a language to pick its script; one model covers all languages in Latin script.
var language: NLLanguage?
switch algorithmName {
case "crf": algorithm = .crf(revision: nil)
case "bert": algorithm = .transferLearning(.bertEmbedding, revision: 1)
    language = .english
default:
    print("Unknown algorithm \(algorithmName). Use crf or bert.")
    exit(64)
}

let data = try TrainingData(folder: packageFolder.appendingPathComponent("Data"))
var random = SeededGenerator(seed: 20_261_207)

func lines(heldOutNames: Bool, perLanguage: Int) -> [LabeledLine] {
    let generator = LineGenerator(data: data, usesHeldOutNames: heldOutNames)
    return TrainingData.languages.flatMap { generator.lines(count: perLanguage, language: $0, using: &random) }.shuffled(using: &random)
}

let training = lines(heldOutNames: false, perLanguage: linesPerLanguage)
let validation = lines(heldOutNames: false, perLanguage: max(linesPerLanguage / 10, 50))
let unseenNames = lines(heldOutNames: true, perLanguage: max(linesPerLanguage / 10, 50))
print("Training on \(training.count) lines (\(algorithmName)); for example:")
for line in training.prefix(6) {
    print("  " + zip(line.tokens, line.labels).map { $1 == TrainedModel.otherLabel ? $0 : "[\($0)|\($1.prefix(1))]" }.joined(separator: " "))
}

let start = Date()
let tagger = try MLWordTagger(
    trainingData: training.map { (tokens: $0.tokens, labels: $0.labels) },
    parameters: .init(validationData: validation.map { (tokens: $0.tokens, labels: $0.labels) }, algorithm: algorithm, language: language))
print(String(format: "Trained in %.0f s", Date().timeIntervalSince(start)))

/// Per kind of information: how many of its pieces the model finds, and how many of the pieces it marks are right.
func score(_ lines: [LabeledLine], title: String) throws {
    var expected: [String: Int] = [:], found: [String: Int] = [:], predicted: [String: Int] = [:], correct: [String: Int] = [:]
    // Whatever the kind: how much of the personal information is marked at all, and how much is marked that is not personal.
    var personal = 0, personalMarked = 0, plain = 0, plainMarked = 0
    var shown = 0
    for line in lines {
        let labels = try tagger.prediction(from: line.tokens)
        for (label, truth) in zip(labels, line.labels) {
            let isMarked = label != TrainedModel.otherLabel
            if truth == TrainedModel.otherLabel { plain += 1; if isMarked { plainMarked += 1 } } else { personal += 1; if isMarked { personalMarked += 1 } }
            if truth != TrainedModel.otherLabel { expected[truth, default: 0] += 1; if label == truth { found[truth, default: 0] += 1 } }
            if label != TrainedModel.otherLabel { predicted[label, default: 0] += 1; if label == truth { correct[label, default: 0] += 1 } }
        }
        if CommandLine.arguments.contains("--show-misses"), labels != line.labels, shown < 25 {
            shown += 1
            print("    " + zip(line.tokens, zip(line.labels, labels)).map { token, pair in
                pair.0 == pair.1 ? token : "\(token)[\(pair.0)→\(pair.1)]"
            }.joined(separator: " "))
        }
    }
    print(title + ":")
    for label in expected.keys.sorted() {
        print(String(format: "  %@ found %.1f %%, right %.1f %%", label.padding(toLength: 8, withPad: " ", startingAt: 0),
                     100 * Double(found[label] ?? 0) / Double(max(expected[label] ?? 0, 1)),
                     100 * Double(correct[label] ?? 0) / Double(max(predicted[label] ?? 0, 1))))
    }
    print(String(format: "  of all personal pieces %.1f %% are marked; of all other pieces %.2f %% are marked",
                 100 * Double(personalMarked) / Double(max(personal, 1)), 100 * Double(plainMarked) / Double(max(plain, 1))))
}
try score(validation, title: "Known names, new lines")
try score(unseenNames, title: "Names never seen in training")

try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)
let modelFile = outputFolder.appendingPathComponent("AutoRedactModel.mlmodel")
// The author is set by hand: the default would write this computer's user name into the file.
try tagger.write(to: modelFile, metadata: MLModelMetadata(
    author: "AutoRedact contributors",
    shortDescription: "Marks personal information in a line of text: names, addresses, bank details, contact details and identifying numbers. Dates, times and amounts are never marked. Trained on generated lines in German, English, French, Spanish, Italian and Dutch.",
    license: "MIT", version: "3"))
let compiledFile = outputFolder.appendingPathComponent("AutoRedactModel.mlmodelc")
try? FileManager.default.removeItem(at: compiledFile)
try FileManager.default.moveItem(at: try MLModel.compileModel(at: modelFile), to: compiledFile)

func size(of url: URL) -> Int {
    let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])?.compactMap { $0 as? URL } ?? [url]
    return (files.isEmpty ? [url] : files).reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
}
print("Wrote \(compiledFile.path) (\(size(of: compiledFile) / 1024) KB)")
