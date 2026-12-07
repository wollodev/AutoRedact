import AutoRedactCore
import Foundation

var args = Array(CommandLine.arguments.dropFirst())
let verbose = args.contains("--verbose")
args.removeAll { $0 == "--verbose" }

// --method apple|model|rules chooses what supports the rules. --names is the older spelling.
var method = DetectionMethod.best
if let option = args.firstIndex(where: { $0 == "--method" || $0 == "--names" }) {
    let choices: [String: DetectionMethod] = ["apple": .systemModel, "model": .trainedModel, "rules": .rules]
    guard option + 1 < args.count, let choice = choices[args[option + 1]] else {
        FileHandle.standardError.write(Data("Error: --method needs one of: apple, model, rules\n".utf8))
        exit(64)
    }
    guard choice.isAvailable else {
        FileHandle.standardError.write(Data("Error: \"\(args[option + 1])\" is not available on this computer.\n".utf8))
        exit(1)
    }
    method = choice
    args.removeSubrange(option...option + 1)
}

guard let first = args.first else {
    print("""
    Usage: autoredact-cli [--verbose] [--method apple|model|rules] <input.pdf|image> [output.pdf]

    Writes a redacted PDF and prints how much was redacted.
      --verbose   Also print the redacted values (sensitive!).
      --method    What supports the rules: Apple's on-device language model (apple), AutoRedact's
                  own model (model) or nothing (rules). Default: the best one available.
    """)
    exit(64)
}
let input = URL(fileURLWithPath: first)
let output = args.count >= 2
    ? URL(fileURLWithPath: args[1])
    : input.deletingPathExtension().appendingPathExtension("redacted.pdf")

do {
    let document = try await Pipeline.process(url: input, method: method)
    if verbose {
        for finding in document.findings {
            let category = finding.category.rawValue.padding(toLength: 8, withPad: " ", startingAt: 0)
            print("p.\(finding.pageIndex + 1)  \(category) \(finding.text)")
        }
    }
    try Exporter.exportPDF(document, to: output)
    let counts = RedactionCategory.allCases.compactMap { category -> String? in
        let count = document.findings.filter { $0.category == category }.count
        return count > 0 ? "\(category.rawValue): \(count)" : nil
    }
    print("Redacted \(document.findings.count) areas (\(counts.joined(separator: ", "))) -> \(output.path)")
} catch {
    FileHandle.standardError.write(Data("Error: \(error.localizedDescription)\n".utf8))
    exit(1)
}
