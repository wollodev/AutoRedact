import AutoRedactCore
import XCTest

final class DetectorTests: XCTestCase {
    /// Stacks the given strings as lines of one page and returns the redacted texts.
    private func detect(_ strings: [String]) -> [String] {
        let lines = strings.enumerated().map { index, text in
            TextLine(text: text, rect: CGRect(x: 0.1, y: 0.05 + 0.03 * Double(index), width: 0.8, height: 0.02))
        }
        return Detector().detect(pages: [lines]).map(\.text)
    }

    func testGermanDocument() {
        let found = detect([
            "Herrn Maximilian Bergmann",
            "Rosenweg 7a",
            "50823 Köln",
            "Kundennummer: 4711-0815",
            "Sehr geehrter Herr Bergmann,",
            "IBAN: DE89 3704 0044 0532 0130 00   BIC: COBADEFFXXX",
            "Tel.: 0221 / 123 45 67   E-Mail: info@example.de",
            "Steuernummer 215/5432/1098",
        ])
        for expected in ["Maximilian Bergmann", "Rosenweg 7a", "50823 Köln", "4711-0815", "Bergmann",
                         "DE89 3704 0044 0532 0130 00", "COBADEFFXXX", "0221 / 123 45 67", "info@example.de",
                         "215/5432/1098"] {
            XCTAssertTrue(found.contains(expected), "missing \(expected) in \(found)")
        }
    }

    func testEnglishDocument() {
        let found = detect([
            "Mr John O'Connor",
            "Flat 3, 14 Maple Avenue",
            "Manchester M14 5RT",
            "Account Number: 8841-2290",
            "Tenant ID 55731",
            "Dear Mr O'Connor,",
            "Sort code: 20-45-77   IBAN: GB29 NWBK 6016 1331 9268 19",
            "Call us on +44 20 7946 0959 or (555) 123-4567.",
            "742 Evergreen Terrace, Springfield, IL 62704   SSN 123-45-6789",
        ])
        for expected in ["John O'Connor", "Flat 3, 14 Maple Avenue", "Manchester M14 5RT", "8841-2290", "55731",
                         "20-45-77", "GB29 NWBK 6016 1331 9268 19", "+44 20 7946 0959", "(555) 123-4567",
                         "742 Evergreen Terrace", "Springfield, IL 62704", "123-45-6789"] {
            XCTAssertTrue(found.contains(expected), "missing \(expected) in \(found)")
        }
    }

    func testAmountsAndDatesAreKept() {
        let found = detect([
            "Nebenkostenabrechnung 2025",
            "Abrechnungszeitraum 01.01.2025 – 31.12.2025",
            "Grundsteuer                 2.450,00 €      306,25 €",
            "Gehweg Reinigung              120,00 €       15,00 €",
            "Nachzahlung                                 375,40 €",
            "Service Charge Statement 2025",
            "12 Months cleaning          1,280.00        160.00",
            "Car park lighting             120.00         15.00",
            "Balance due                                £375.40",
            "Rechnungsdatum: 12.03.2026",
        ])
        XCTAssertEqual(found, [])
    }

    func testValueBelowLabel() {
        let label = TextLine(text: "Vertragsnummer", rect: CGRect(x: 0.6, y: 0.10, width: 0.2, height: 0.02))
        let value = TextLine(text: "VK-99812-B", rect: CGRect(x: 0.6, y: 0.13, width: 0.15, height: 0.02))
        let other = TextLine(text: "Datum 12.03.2026", rect: CGRect(x: 0.1, y: 0.13, width: 0.2, height: 0.02))
        let found = Detector().detect(pages: [[label, value, other]]).map(\.text)
        XCTAssertEqual(found, ["VK-99812-B"])
    }

    func testNameIsRedactedEverywhere() {
        let found = detect(["Mieter: Petra Schneider", "wie mit Schneider besprochen"])
        XCTAssertEqual(found.filter { $0 == "Schneider" }.count, 1)
        XCTAssertTrue(found.contains("Petra Schneider"))
    }

    func testNameInAddressBlock() {
        // Works without the language model: salutation above, street address below.
        XCTAssertTrue(detect(["Herrn", "Zbigniew Okonkwo", "Rosenweg 7a", "50823 Köln"]).contains("Zbigniew Okonkwo"))
        XCTAssertTrue(detect(["Zbigniew Okonkwo", "12 Main Street", "Springfield, IL 62704"]).contains("Zbigniew Okonkwo"))
        // A heading above an address is not a name.
        XCTAssertFalse(detect(["Service Charge Statement", "12 Main Street"]).contains("Service Charge Statement"))
    }

    func testRedactedTextUsesPlaceholders() {
        let lines = ["Mieter: Petra Schneider", "IBAN: DE89 3704 0044 0532 0130 00", "Nachzahlung 375,40 €"].enumerated().map {
            TextLine(text: $1, rect: CGRect(x: 0.1, y: 0.05 + 0.03 * Double($0), width: 0.8, height: 0.02))
        }
        let text = Detector().analyze(pages: [lines]).redactedText
        XCTAssertEqual(text, ["Mieter: [NAME]\nIBAN: [BANK]\nNachzahlung 375,40 €"])
    }

    func testRedactedTextKeepsTableRowsTogether() {
        // OCR order is column by column; the text must come out row by row.
        func cell(_ text: String, x: Double, y: Double) -> TextLine {
            TextLine(text: text, rect: CGRect(x: x, y: y, width: 0.15, height: 0.012))
        }
        let lines = [cell("Grundsteuer", x: 0.1, y: 0.50), cell("Wasser", x: 0.1, y: 0.52),
                     cell("2.450,00 €", x: 0.4, y: 0.503), cell("3.912,40 €", x: 0.4, y: 0.523),
                     cell("306,25 €", x: 0.7, y: 0.506), cell("489,05 €", x: 0.7, y: 0.526)]
        let text = Detector().analyze(pages: [lines]).redactedText
        XCTAssertEqual(text, ["Grundsteuer\t2.450,00 €\t306,25 €\nWasser\t3.912,40 €\t489,05 €"])
    }
}
