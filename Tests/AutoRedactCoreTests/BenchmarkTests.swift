@testable import AutoRedactCore
import XCTest

/// Compares the detection methods on the sample corpus: rules alone, the system's name tagger,
/// AutoRedact's own model and Apple's on-device language model.
///
/// Run `scripts/benchmark.sh` to see the tables. The language model is only measured where it is available.
final class BenchmarkTests: XCTestCase {
    private struct Method {
        let title: String
        /// What is suggested for a page; nil lets the system's name tagger run instead.
        let suggestions: (TextPage, Detector) async -> [Suggestion]?
    }

    private struct Result {
        let title: String
        var all = CorpusReport()
        /// Documents written after all rules and models were finished, so nothing was tuned on them.
        var finalCheck = CorpusReport()
        var seconds = 0.0
    }

    private var methods: [Method] {
        var methods = [
            Method(title: "Rules only") { _, _ in [] },
            Method(title: "Rules + system name tagger") { _, _ in nil },
        ]
        if DetectionMethod.trainedModel.isAvailable {
            methods.append(Method(title: "Rules + own model") { page, detector in await DetectionMethod.trainedModel.suggestions(on: page.lines, detector: detector) })
        }
        // A model that is still being worked on: AUTOREDACT_MODEL=/path/to/AutoRedactModel.mlmodelc
        if let path = ProcessInfo.processInfo.environment["AUTOREDACT_MODEL"],
           let candidate = try? TrainedModel(compiledModelAt: URL(fileURLWithPath: path)) {
            methods.append(Method(title: "Rules + candidate model") { page, _ in page.lines.flatMap { candidate.suggestions(in: $0.text) } })
        }
        if SystemModel.isAvailable, ProcessInfo.processInfo.environment["AUTOREDACT_SKIP_SYSTEM_MODEL"] == nil {
            methods.append(Method(title: "Rules + Apple language model") { page, detector in
                // As in the app: where the language model gives no answer, the own model steps in.
                if let answer = await DetectionMethod.systemModel.suggestions(on: page.lines, detector: detector) { return answer }
                return await DetectionMethod.trainedModel.suggestions(on: page.lines, detector: detector)
            })
        }
        return methods
    }

    func testCompareDetectionMethods() async throws {
        let documents = try CorpusDocument.loadAll()
        let detector = Detector()
        var results: [Result] = []
        for method in methods {
            var result = Result(title: method.title)
            for document in documents {
                var page = document.page
                let start = Date()
                page.suggestions = await method.suggestions(page, detector)
                let hits = detector.hits(on: [page])[0]
                result.seconds += Date().timeIntervalSince(start)
                result.all.add(document, hits: hits)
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
            XCTAssertGreaterThan(own.all.total.recall, rules.all.total.recall)
            XCTAssertGreaterThanOrEqual(own.all.total.precision, 0.96)
        }
    }

    private func table(_ results: [Result], documentCount: Int) -> String {
        func percent(_ value: Double) -> String { String(format: "%5.1f %%", value * 100) }
        let kinds: [RedactionCategory] = [.name, .address, .bank, .contact, .id]
        func rows(_ report: (Result) -> CorpusReport, withTime: Bool) -> [String] {
            var lines = ["| Method | Found | Needed | Names | Addresses | Bank | Contact | Numbers |" + (withTime ? " Time per page |" : ""),
                         "|---|---|---|---|---|---|---|---|" + (withTime ? "---|" : "")]
            for result in results {
                let report = report(result)
                lines.append("| \(result.title) | \(percent(report.total.recall)) | \(percent(report.total.precision)) | "
                    + kinds.map { percent(report.score(for: $0).recall) }.joined(separator: " | ") + " |"
                    + (withTime ? " \(String(format: "%.2f s", result.seconds / Double(max(report.pageCount, 1)))) |" : ""))
            }
            return lines
        }
        var lines = ["BENCHMARK-START", "All \(documentCount) documents:", ""]
        lines += rows({ $0.all }, withTime: true)
        lines += ["", "Only the final check, a set of documents written after the rules and models were finished:", ""]
        lines += rows({ $0.finalCheck }, withTime: false)
        lines.append("BENCHMARK-END")
        return lines.joined(separator: "\n")
    }
}
