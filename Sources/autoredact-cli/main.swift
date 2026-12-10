import AutoRedactCore
import Foundation

var args = Array(CommandLine.arguments.dropFirst())
let verbose = args.contains("--verbose")
args.removeAll { $0 == "--verbose" }
let keepsText = !args.contains("--no-text")
args.removeAll { $0 == "--no-text" }

// --method apple|model chooses which model supports the rules. --names is the older spelling.
var method = DetectionMethod.standard
if let option = args.firstIndex(where: { $0 == "--method" || $0 == "--names" }) {
    let choices: [String: DetectionMethod] = ["apple": .systemModel, "model": .trainedModel]
    guard option + 1 < args.count, let choice = choices[args[option + 1]] else {
        FileHandle.standardError.write(Data("Error: --method needs one of: apple, model\n".utf8))
        exit(64)
    }
    if choice == .systemModel, !choice.isAvailable {
        // The pipeline falls back by itself. Say so, because the result will differ from what was asked for.
        FileHandle.standardError.write(Data("Note: Apple Intelligence is not available on this computer. Using AutoRedact's own model instead.\n".utf8))
    }
    method = choice
    args.removeSubrange(option...option + 1)
}

guard let first = args.first else {
    print("""
    Usage: autoredact-cli [--verbose] [--no-text] [--method apple|model] <input.pdf|image> [output.pdf]

    Writes a redacted PDF and prints how much was redacted.
      --verbose   Also print the redacted values (sensitive!).
      --no-text   Write pictures of the pages only. By default the text of a PDF that has text can
                  still be selected and searched in the result, as far as it is not redacted.
      --method    Which model supports the rules: Apple's on-device language model (apple), which
                  finds more and is slower, or AutoRedact's own model (model). Default: model.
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
    try Exporter.exportPDF(document, to: output, keepsText: keepsText)
    let counts = RedactionCategory.allCases.compactMap { category -> String? in
        let count = document.findings.filter { $0.category == category }.count
        return count > 0 ? "\(category.rawValue): \(count)" : nil
    }
    print("Redacted \(document.findings.count) areas (\(counts.joined(separator: ", "))) -> \(output.path)")
} catch {
    FileHandle.standardError.write(Data("Error: \(error.localizedDescription)\n".utf8))
    exit(1)
}
