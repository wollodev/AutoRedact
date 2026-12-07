@testable import AutoRedactCore
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest

final class TrainedNameModelTests: XCTestCase {
    func testTokensKeepAbbreviationsAndCompoundNamesTogether() {
        let text = "Herrn Dr. M. O'Connor-Smith, geb. 12.03.1980"
        XCTAssertEqual(NameTokenizer.tokens(in: text).map { String(text[$0]) },
                       ["Herrn", "Dr.", "M.", "O'Connor-Smith", ",", "geb.", "12", ".", "03", ".", "1980"])
        XCTAssertEqual(NameTokenizer.tokens(in: "  ").count, 0)
    }

    func testBundledModelFindsNames() throws {
        let model = try XCTUnwrap(TrainedNameModel.bundled, "The name model is missing from the package resources.")
        XCTAssertEqual(model.names(in: "Herrn Jonas Wiedemann"), ["Jonas Wiedemann"])
        XCTAssertEqual(model.names(in: "Present: Graham Pettifer, Lorna MacAllister and 14 other residents"),
                       ["Graham Pettifer", "Lorna MacAllister"])
        XCTAssertEqual(model.names(in: "Die Kaution überweisen Sie bitte an Herrn Petersen."), ["Petersen"])
        XCTAssertEqual(model.names(in: "Nachzahlung 115,96 €"), [])
        XCTAssertEqual(model.names(in: "Stadtwerke Lindental GmbH Kundenservice"), [])
        XCTAssertEqual(model.names(in: ""), [])
    }

    func testChoicesOfNameDetection() async {
        XCTAssertTrue(NameDetection.rules.isAvailable)
        XCTAssertTrue(NameDetection.trainedModel.isAvailable)
        XCTAssertNotEqual(NameDetection.best, .rules)

        // What exactly the model finds is checked in testBundledModelFindsNames with clear-cut lines. Its
        // answers for borderline lines differ between system versions, so this test only checks the plumbing.
        let line = TextLine(text: "Die Berechnung hat unsere Mitarbeiterin Anna Müller erstellt.", rect: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.02))
        let detector = Detector()
        let withRules = await NameDetection.rules.names(on: [line], detector: detector)
        let withModel = await NameDetection.trainedModel.names(on: [line], detector: detector)
        XCTAssertEqual(withRules, [])
        XCTAssertNotNil(withModel)
        XCTAssertEqual(detector.analyze(pages: [[line]], suggestedNames: [withRules]).findings.map(\.text), [])
        XCTAssertEqual(detector.analyze(pages: [[line]], suggestedNames: [["Anna Müller"]]).findings.map(\.text), ["Anna Müller"])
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
        let document = try await Pipeline.process(inputs: [.imageData(data as Data), .imageData(data as Data)], names: .trainedModel) { steps.add($0) }
        XCTAssertEqual(document.pages.count, 2)
        XCTAssertTrue(document.findings.isEmpty)

        let log = steps.all
        XCTAssertEqual(log.first?.step, .loading)
        XCTAssertTrue(log.contains { $0.step == .readingText(page: 2, of: 2) })
        XCTAssertTrue(log.contains { $0.step == .findingNames(page: 1, of: 2) })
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
