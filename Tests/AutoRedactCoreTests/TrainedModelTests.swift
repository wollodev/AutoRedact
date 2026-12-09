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
            ("BLZ 370 400 44", "bank 370 400 44"),
            ("Bankverbindung: Konto 4711000 bei der Sparkasse (BLZ 12345678)", "bank 12345678"),
            ("Sort code 20-45-77", "bank 20-45-77"),
            ("Vorgang KD-2025-7781", "id KD-2025-7781"),
        ]
        let found = expected.filter { example in
            model.suggestions(in: example.line).contains { "\($0.category.rawValue) \($0.text)" == example.finding }
        }
        XCTAssertGreaterThanOrEqual(found.count, 12, "Only found: \(found.map(\.finding))")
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

    /// Dates in every form, language and place. None of them may be redacted, with the rules alone or with
    /// the model, and the model itself should rarely even propose one.
    ///
    /// What the model says about the other words of a line may differ between system versions, so with the
    /// model only the dates are looked at: nothing that is redacted may reach into one.
    func testDatesStayInEveryFormAndPlace() throws {
        let model = try XCTUnwrap(TrainedModel.bundled)
        let detector = Detector()
        var proposed = 0, lineCount = 0
        for (language, contexts) in Self.dateContexts {
            for date in Self.dates(language: language) {
                for context in contexts {
                    let text = context.replacingOccurrences(of: "#", with: date)
                    let line = TextLine(text: text, rect: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.02))
                    let suggestions = model.suggestions(in: text)
                    lineCount += 1
                    if suggestions.contains(where: { $0.text.contains(where: \.isNumber) }) { proposed += 1 }
                    XCTAssertEqual(detector.analyze(pages: [[line]], suggestions: [[]]).findings.map(\.text), [], "rules: \(text)")

                    var dates: [Range<String.Index>] = []
                    var start = text.startIndex
                    while let range = text.range(of: date, range: start..<text.endIndex) { dates.append(range); start = range.upperBound }
                    let hits = detector.hits(on: [TextPage(lines: [line], suggestions: suggestions)])[0].hits(inLine: 0)
                    for hit in hits where dates.contains(where: { $0.overlaps(hit.range) }) {
                        XCTFail("model: “\(text[hit.range])” is redacted in “\(text)”")
                    }
                }
            }
        }
        XCTAssertGreaterThan(lineCount, 3000)
        XCTAssertLessThan(Double(proposed) / Double(lineCount), 0.02, "The model proposes dates on \(proposed) of \(lineCount) lines.")
    }

    private static let dateContexts: [String: [String]] = [
        "de": ["#", "Datum: #", "Rechnungsdatum #", "Im #", "Am #", "Zum #", "Ab # gilt der neue Abschlag.", "Bis #", "Seit #", "vom # bis #", "Stand #",
               "Köln, den #", "Köln, #", "Fällig am #", "Zeitraum # – #", "Am # erfolgte die Ablesung.", "Die Rechnung vom # ist offen.",
               "Ihr Schreiben vom #", "# Lastschrift Stadtwerke -64,00", "Wertstellung #", "Vertragsbeginn #", "Im Monat # betrug der Verbrauch 312 kWh.",
               "An der Abrechnung # ändert sich nichts.", "Auf dem Kontoauszug #", "Unterschrift, #"],
        "en": ["#", "Date: #", "Invoice date #", "Due #", "On #", "From # to #", "from # until #", "As of #", "Since #", "Period # - #", "London, #",
               "Statement date: #", "# Card payment -12.40", "Payment received on #. Thank you.", "Your tenancy began on #.", "Signed, #", "valid until #"],
        "fr": ["#", "Date : #", "Le #", "Paris, le #", "Du # au #", "Échéance le #", "Période du # au #", "Facture du #", "à compter du #",
               "depuis le #", "# Prélèvement -64,00", "Fait à Lyon, le #"],
        "es": ["#", "Fecha: #", "El #", "Madrid, a #", "Del # al #", "Vencimiento #", "Periodo del # al #", "Factura de #", "desde el #",
               "# Recibo -64,00", "En Madrid, a #"],
        "it": ["#", "Data: #", "Il #", "Roma, #", "Dal # al #", "Scadenza #", "Periodo dal # al #", "Fattura del #", "a partire dal #",
               "# Addebito -64,00", "Roma, lì #"],
        "nl": ["#", "Datum: #", "Op #", "Amsterdam, #", "Van # tot #", "Vervaldatum #", "Periode # t/m #", "Factuur van #", "vanaf #", "sinds #",
               "# Incasso -64,00"],
    ]

    private static func dates(language: String) -> [String] {
        let months: [String: [String]] = [
            "de": ["Januar", "März", "Mai", "August", "Dezember", "Jan.", "Okt.", "Dez."], "en": ["January", "March", "May", "August", "Jun", "Sept", "Dec"],
            "fr": ["janvier", "mars", "août", "décembre", "févr.", "juil."], "es": ["enero", "marzo", "agosto", "diciembre", "sept."],
            "it": ["gennaio", "marzo", "agosto", "dicembre", "ott."], "nl": ["januari", "maart", "mei", "augustus", "okt."],
        ]
        var dates: [String] = []
        for (day, month, year) in [(14, 1, 2026), (3, 11, 1998), (31, 12, 2025), (5, 9, 2019)] {
            let dd = String(format: "%02d", day), mm = String(format: "%02d", month), yy = String(format: "%02d", year % 100)
            dates += ["\(dd).\(mm).\(year)", "\(day).\(month).\(year)", "\(dd).\(mm).\(yy)", "\(dd)/\(mm)/\(year)", "\(dd)-\(mm)-\(year)", "\(year)-\(mm)-\(dd)",
                      "\(day)/\(month)/\(yy)", "\(mm)/\(year)", "\(mm).\(year)", "\(dd).\(mm).", "\(dd). \(mm). \(year)", "\(dd).\(mm).\(year) 09:41",
                      "\(year)/\(year + 1)", "\(year)/\(String(format: "%02d", (year + 1) % 100))", "\(dd).\(mm).-\(dd).\(mm).\(year)"]
            if language == "en" { dates += ["\(mm)/\(dd)/\(year)"] }
        }
        for (index, name) in (months[language] ?? []).enumerated() {
            let day = [14, 3, 31, 5][index % 4], year = [2026, 1998, 2025, 2019][index % 4]
            dates += ["\(name) \(year)", "\(day) \(name) \(year)", "\(day). \(name) \(year)"]
            if language == "en" { dates += ["\(name) \(day), \(year)", "\(day)th \(name) \(year)"] }
            if language == "es" { dates += ["\(day) de \(name) de \(year)", "\(name) de \(year)"] }
            if language == "fr" { dates += ["1er \(name) \(year)"] }
        }
        return dates
    }

    func testChoicesOfDetectionMethod() async {
        XCTAssertEqual(DetectionMethod.allCases, [.systemModel, .trainedModel], "Two models to choose from, the more thorough one first.")
        XCTAssertTrue(DetectionMethod.trainedModel.isAvailable)
        XCTAssertEqual(DetectionMethod.standard, .trainedModel)
        XCTAssertNil(DetectionMethod(rawValue: "rules"), "A stored choice of the rules alone no longer counts.")

        let line = TextLine(text: "Die Berechnung hat unsere Mitarbeiterin Anna Müller erstellt.", rect: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.02))
        let detector = Detector()
        let withModel = await DetectionMethod.trainedModel.suggestions(on: [line], detector: detector)
        XCTAssertNotNil(withModel)
        XCTAssertEqual(detector.analyze(pages: [[line]], suggestions: [[]]).findings.map(\.text), [])
        XCTAssertEqual(detector.analyze(pages: [[line]], suggestions: [[Suggestion("Anna Müller", .name)]]).findings.map(\.text), ["Anna Müller"])
    }

    func testOwnModelStepsInWithoutAppleIntelligence() {
        // A device without Apple Intelligence: only AutoRedact's own model works.
        let withoutAppleIntelligence: (DetectionMethod) -> Bool = { $0 == .trainedModel }
        XCTAssertEqual(DetectionMethod.usable(preferring: .systemModel, isAvailable: withoutAppleIntelligence), .trainedModel)
        XCTAssertEqual(DetectionMethod.usable(preferring: .trainedModel, isAvailable: withoutAppleIntelligence), .trainedModel)

        // With both, the choice counts.
        XCTAssertEqual(DetectionMethod.usable(preferring: .systemModel, isAvailable: { _ in true }), .systemModel)
        XCTAssertEqual(DetectionMethod.usable(preferring: .trainedModel, isAvailable: { _ in true }), .trainedModel)
        // Without any model the rules work alone.
        XCTAssertNil(DetectionMethod.usable(preferring: .systemModel, isAvailable: { _ in false }))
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
