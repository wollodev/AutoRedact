@testable import AutoRedactCore
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest

final class TrainedModelTests: XCTestCase {
    func testTokensKeepAbbreviationsAndCompoundNamesTogether() {
        let text = "Herrn Dr. M. O'Connor-Smith, geb. 12.03.1980"
        XCTAssertEqual(ModelTokenizer.tokens(in: text).map { String(text[$0]) },
                       ["Herrn", "Dr.", "M.", "O'Connor-Smith", ",", "geb.", "12", ".", "03", ".", "1980"])
        let codes = "IBAN DE89 3704, Zähler 1ESY116, Rosenweg 7a"
        XCTAssertEqual(ModelTokenizer.tokens(in: codes).map { String(codes[$0]) },
                       ["IBAN", "DE89", "3704", ",", "Zähler", "1ESY116", ",", "Rosenweg", "7a"])
        XCTAssertEqual(ModelTokenizer.tokens(in: "  ").count, 0)
    }

    /// What the model answers for a borderline line differs a little between system versions, so the
    /// model is checked on clear-cut lines and may miss a few. The corpus test measures it properly.
    func testBundledModelFindsPersonalData() throws {
        let model = try XCTUnwrap(TrainedModel.bundled, "The model is missing from the package resources.")
        let expected: [(line: String, finding: String)] = [
            ("Herrn Jonas Wiedemann", "name Jonas Wiedemann"),
            ("Sehr geehrte Frau Müller,", "name Müller"),
            ("Present: Graham Pettifer, Lorna MacAllister and 14 other residents", "name Lorna MacAllister"),
            ("Die Berechnung hat unsere Mitarbeiterin Anna Schmidt erstellt.", "name Anna Schmidt"),
            ("Kundennummer: 300 4471 882", "id 300 4471 882"),
            ("Policy number: AB-123456", "id AB-123456"),
            ("IBAN: DE02 1203 0000 0000 2020 51", "bank DE02 1203 0000 0000 2020 51"),
            ("Sie erreichen mich tagsüber unter 0172 5550163.", "contact 0172 5550163"),
            ("E-Mail: anna.schmidt@example.org", "contact anna.schmidt@example.org"),
            ("wohnhaft Kastanienallee 31, 28205 Bremen", "address Kastanienallee 31"),
            ("Current address: 57 Orchard Hill Road, Portland, OR 97205", "address 57 Orchard Hill Road"),
            ("Mevrouw Lotte Visser", "name Lotte Visser"),
        ]
        let found = expected.filter { example in
            model.suggestions(in: example.line).contains { "\($0.category.rawValue) \($0.text)" == example.finding }
        }
        XCTAssertGreaterThanOrEqual(found.count, 9, "Only found: \(found.map(\.finding))")
        XCTAssertEqual(model.suggestions(in: ""), [])
    }

    func testAmountsAndDatesStayWhateverTheModelSays() throws {
        let model = try XCTUnwrap(TrainedModel.bundled)
        let detector = Detector()
        for text in ["Nachzahlung 115,96 €", "Abrechnungszeitraum 01.01.2025 bis 31.12.2025", "142,80 € | 11,90 €",
                     "Total due by 03/05/2026 $49.80", "CHF 1'184.70", "Il canone annuo è di 9.600,00 euro", "Btw 21 % 927,78", "2.845 kWh x 32,80 ct"] {
            let line = TextLine(text: text, rect: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.02))
            let findings = detector.analyze(pages: [[line]], suggestions: [model.suggestions(in: text)]).findings
            XCTAssertEqual(findings.map(\.text), [], text)
        }
    }

    func testChoicesOfDetectionMethod() async {
        XCTAssertTrue(DetectionMethod.rules.isAvailable)
        XCTAssertTrue(DetectionMethod.trainedModel.isAvailable)
        XCTAssertEqual(DetectionMethod.standard, .trainedModel)

        let line = TextLine(text: "Die Berechnung hat unsere Mitarbeiterin Anna Müller erstellt.", rect: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.02))
        let detector = Detector()
        let withRules = await DetectionMethod.rules.suggestions(on: [line], detector: detector)
        let withModel = await DetectionMethod.trainedModel.suggestions(on: [line], detector: detector)
        XCTAssertEqual(withRules, [])
        XCTAssertNotNil(withModel)
        XCTAssertEqual(detector.analyze(pages: [[line]], suggestions: [withRules]).findings.map(\.text), [])
        XCTAssertEqual(detector.analyze(pages: [[line]], suggestions: [[Suggestion("Anna Müller", .name)]]).findings.map(\.text), ["Anna Müller"])
    }

    func testPipelineReportsProgress() async throws {
        // A blank page: nothing to find, but every step runs.
        let context = try XCTUnwrap(CGContext(data: nil, width: 600, height: 800, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 600, height: 800))
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let steps = ProgressLog()
        let document = try await Pipeline.process(inputs: [.imageData(data as Data), .imageData(data as Data)], method: .trainedModel) { steps.add($0) }
        XCTAssertEqual(document.pages.count, 2)
        XCTAssertTrue(document.findings.isEmpty)

        let log = steps.all
        XCTAssertEqual(log.first?.step, .loading)
        XCTAssertTrue(log.contains { $0.step == .readingText(page: 2, of: 2) })
        XCTAssertTrue(log.contains { $0.step == .askingModel(page: 1, of: 2) })
        XCTAssertTrue(log.contains { $0.step == .lookingAtImages(page: 2, of: 2) })
        XCTAssertEqual(log.map(\.fraction), log.map(\.fraction).sorted(), "Progress never goes backwards.")
        XCTAssertLessThanOrEqual(log.last?.fraction ?? 2, 1)
    }
}

private final class ProgressLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [PipelineProgress] = []
    func add(_ progress: PipelineProgress) { lock.lock(); entries.append(progress); lock.unlock() }
    var all: [PipelineProgress] { lock.lock(); defer { lock.unlock() }; return entries }
}
