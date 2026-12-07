import AutoRedactCore
import Foundation

var args = Array(CommandLine.arguments.dropFirst())
let verbose = args.contains("--verbose")
let useLanguageModel = !args.contains("--no-model")
args.removeAll { $0 == "--verbose" || $0 == "--no-model" }
guard let first = args.first else {
    print("""
    Usage: autoredact-cli [--verbose] [--no-model] <input.pdf|image> [output.pdf]

    Writes a redacted PDF and prints how much was redacted.
      --verbose   Also print the redacted values (sensitive!).
      --no-model  Do not ask the system's on-device language model for names.
    """)
    exit(64)
}
let input = URL(fileURLWithPath: first)
let output = args.count >= 2
    ? URL(fileURLWithPath: args[1])
    : input.deletingPathExtension().appendingPathExtension("redacted.pdf")

do {
    let document = try await Pipeline.process(url: input, useLanguageModel: useLanguageModel)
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
