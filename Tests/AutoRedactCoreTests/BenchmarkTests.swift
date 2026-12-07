@testable import AutoRedactCore
import XCTest

/// Compares the ways of finding names on the sample corpus: rules alone, the system's name tagger,
/// AutoRedact's own model and Apple's on-device language model.
///
/// Run `scripts/benchmark.sh` to see the table. The language model is only measured where it is available.
final class BenchmarkTests: XCTestCase {
    private struct Method {
        let title: String
        /// The names suggested for a page; nil lets the system's name tagger run instead.
        let names: (TextPage, Detector) async -> [String]?
    }

    private struct Result {
        let title: String
        var all = CorpusReport()
        /// Only the documents with names in running text, where the rules have least to hold on to.
        var runningText = CorpusReport()
        /// Documents written after all rules and models were finished, so nothing was tuned on them.
        var finalCheck = CorpusReport()
        var seconds = 0.0
    }

    private var methods: [Method] {
        var methods = [
            Method(title: "Rules only") { _, _ in [] },
            Method(title: "Rules + system name tagger") { _, _ in nil },
        ]
        if let model = TrainedNameModel.bundled {
            methods.append(Method(title: "Rules + own model") { page, _ in page.lines.flatMap { model.names(in: $0.text) } })
        }
        // A model that is still being worked on: AUTOREDACT_NAME_MODEL=/path/to/AutoRedactNames.mlmodelc
        if let path = ProcessInfo.processInfo.environment["AUTOREDACT_NAME_MODEL"],
           let candidate = try? TrainedNameModel(compiledModelAt: URL(fileURLWithPath: path)) {
            methods.append(Method(title: "Rules + candidate model") { page, _ in page.lines.flatMap { candidate.names(in: $0.text) } })
        }
        if SystemNameModel.isAvailable {
            methods.append(Method(title: "Rules + Apple language model") { page, detector in
                let rows = detector.rowsThatMayNameAPerson(on: page.lines)
                return rows.isEmpty ? [] : await SystemNameModel.names(in: rows)
            })
        }
        return methods
    }

    func testCompareNameDetection() async throws {
        let documents = try CorpusDocument.loadAll()
        let detector = Detector()
        var results: [Result] = []
        for method in methods {
            var result = Result(title: method.title)
            for document in documents {
                var page = document.page
                let start = Date()
                page.suggestedNames = await method.names(page, detector)
                let hits = detector.hits(on: [page])[0]
                result.seconds += Date().timeIntervalSince(start)
                result.all.add(document, hits: hits)
                if document.group == "names-in-running-text" { result.runningText.add(document, hits: hits) }
                if document.group == "final-check" { result.finalCheck.add(document, hits: hits) }
            }
            results.append(result)
        }

        print(table(results, documentCount: documents.count))
        // Every miss and needless redaction per method: AUTOREDACT_BENCHMARK_DETAILS=/path/to/folder
        if let folder = ProcessInfo.processInfo.environment["AUTOREDACT_BENCHMARK_DETAILS"] {
            for result in results {
                let file = URL(fileURLWithPath: folder).appendingPathComponent(result.title.replacingOccurrences(of: " + ", with: "-") + ".txt")
                try result.all.summary.write(to: file, atomically: true, encoding: .utf8)
            }
        }

        // The own model must help and must not make the detector redact much more without need.
        if let rules = results.first(where: { $0.title == "Rules only" }), let own = results.first(where: { $0.title == "Rules + own model" }) {
            XCTAssertGreaterThan(own.all.score(for: .name).recall, rules.all.score(for: .name).recall)
            XCTAssertGreaterThanOrEqual(own.all.total.precision, 0.97)
        }
    }

    private func table(_ results: [Result], documentCount: Int) -> String {
        func percent(_ value: Double) -> String { String(format: "%5.1f %%", value * 100) }
        var lines = [
            "BENCHMARK-START",
            "| Method | Everything found | Redactions needed | Names found | Name redactions needed | Names found in running text | Names found in the final check | Time per page |",
            "|---|---|---|---|---|---|---|---|",
        ]
        for result in results {
            let names = result.all.score(for: .name)
            lines.append("| \(result.title) | \(percent(result.all.total.recall)) | \(percent(result.all.total.precision)) | \(percent(names.recall)) "
                + "| \(percent(names.precision)) | \(percent(result.runningText.score(for: .name).recall)) | \(percent(result.finalCheck.score(for: .name).recall)) "
                + "| \(String(format: "%.2f s", result.seconds / Double(max(result.all.pageCount, 1)))) |")
        }
        lines.append("")
        lines.append("\(documentCount) invented documents in six languages. Percentages count characters, so a half-redacted name counts as half found.")
        lines.append("The final check is a set of documents written after the rules and models were finished; nothing was tuned on it.")
        lines.append("BENCHMARK-END")
        return lines.joined(separator: "\n")
    }
}
