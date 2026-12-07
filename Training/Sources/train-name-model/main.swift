import AutoRedactCore
import CoreML
import CreateML
import Foundation
import NaturalLanguage

// Usage: swift run -c release train-name-model [crf|bert] [lines per language] [output folder]
//
// Generates example lines from the templates and name lists in Data/, trains a word tagger on
// them with Create ML and writes AutoRedactNames.mlmodel plus the compiled AutoRedactNames.mlmodelc.

let arguments = Array(CommandLine.arguments.dropFirst())
let algorithmName = arguments.first ?? "crf"
let linesPerLanguage = arguments.count > 1 ? Int(arguments[1]) ?? 6000 : 6000
let packageFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let outputFolder = arguments.count > 2 ? URL(fileURLWithPath: arguments[2]) : packageFolder.appendingPathComponent("Output")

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
    print("  " + zip(line.tokens, line.labels).map { $1 == "O" ? $0 : "[\($0)]" }.joined(separator: " "))
}

let start = Date()
let tagger = try MLWordTagger(
    trainingData: training.map { (tokens: $0.tokens, labels: $0.labels) },
    parameters: .init(validationData: validation.map { (tokens: $0.tokens, labels: $0.labels) }, algorithm: algorithm, language: language))
print(String(format: "Trained in %.0f s", Date().timeIntervalSince(start)))

/// How many of the name pieces the model finds, and how many of its name pieces are right.
func score(_ lines: [LabeledLine], title: String) throws {
    var expected = 0, found = 0, predicted = 0, correct = 0
    for line in lines {
        let labels = try tagger.prediction(from: line.tokens)
        for (label, truth) in zip(labels, line.labels) {
            let isName = truth == TrainedNameModel.nameLabel, saysName = label == TrainedNameModel.nameLabel
            if isName { expected += 1; if saysName { found += 1 } }
            if saysName { predicted += 1; if isName { correct += 1 } }
        }
    }
    if CommandLine.arguments.contains("--show-misses") {
        var shown = 0
        for line in lines where shown < 25 {
            let labels = try tagger.prediction(from: line.tokens)
            if labels != line.labels {
                shown += 1
                print("    " + zip(line.tokens, zip(line.labels, labels)).map { token, pair in
                    pair.0 == pair.1 ? token : (pair.0 == "O" ? "+[\(token)]" : "-[\(token)]")
                }.joined(separator: " "))
            }
        }
    }
    print(String(format: "%@: found %.1f %% of the name pieces, %.1f %% of its name pieces are right",
                 title, 100 * Double(found) / Double(max(expected, 1)), 100 * Double(correct) / Double(max(predicted, 1))))
}
try score(validation, title: "Known names, new lines")
try score(unseenNames, title: "Names never seen in training")

try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)
let modelFile = outputFolder.appendingPathComponent("AutoRedactNames.mlmodel")
// The author is set by hand: the default would write this computer's user name into the file.
try tagger.write(to: modelFile, metadata: MLModelMetadata(
    author: "AutoRedact contributors",
    shortDescription: "Marks the names of people in a line of text. Trained on generated lines in German, English, French, Spanish, Italian and Dutch.",
    license: "MIT", version: "1"))
let compiledFile = outputFolder.appendingPathComponent("AutoRedactNames.mlmodelc")
try? FileManager.default.removeItem(at: compiledFile)
try FileManager.default.moveItem(at: try MLModel.compileModel(at: modelFile), to: compiledFile)

func size(of url: URL) -> Int {
    let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])?.compactMap { $0 as? URL } ?? [url]
    return (files.isEmpty ? [url] : files).reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
}
print("Wrote \(compiledFile.path) (\(size(of: compiledFile) / 1024) KB)")
