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

    func testSwissDocument() {
        let found = detect([
            "Herr",
            "Urs Brunner",
            "Bahnhofstrasse 12",
            "8001 Zürich",
            "Liegenschaft: Seefeldstrasse 45, 8008 Zürich",
            "AHV-Nr. 756.1234.5678.97",
            "Natel: 079 123 45 67   Tel. 044 123 45 67",
            "IBAN CH93 0076 2011 6238 5295 7",
            "UID: CHE-123.456.789 MWST",
        ])
        for expected in ["Urs Brunner", "Bahnhofstrasse 12", "8001 Zürich", "Seefeldstrasse 45", "8008 Zürich",
                         "756.1234.5678.97", "079 123 45 67", "044 123 45 67", "CH93 0076 2011 6238 5295 7",
                         "CHE-123.456.789 MWST"] {
            XCTAssertTrue(found.contains(expected), "missing \(expected) in \(found)")
        }
    }

    func testAustrianDocument() {
        let found = detect([
            "Frau Anna Gruber",
            "Mariahilfer Straße 12/3/7",
            "A-1060 Wien",
            "Objekt: Franz-Josefs-Kai 27, 1010 Wien",
            "SVNR: 1234 010180",
            "Tel.: 01 234 56 78, Mobil 0664 1234567",
            "IBAN: AT61 1904 3002 3457 3201",
            "UID-Nr. ATU12345678",
        ])
        for expected in ["Anna Gruber", "Mariahilfer Straße 12/3/7", "A-1060 Wien", "Franz-Josefs-Kai 27", "1010 Wien",
                         "1234 010180", "01 234 56 78", "0664 1234567", "AT61 1904 3002 3457 3201", "ATU12345678"] {
            XCTAssertTrue(found.contains(expected), "missing \(expected) in \(found)")
        }
    }

    func testFourDigitNumbersAreNotPostcodesWithoutAddressContext() {
        let found = detect([
            "Heizkostenabrechnung 2025",
            "2025 Zürich Versicherung Prämie      1'234.50",
            "Abrechnung 2024 Seite 1",
            "Hauswartung                 CHF 4'800.00      600.00",
            "Gehweg Reinigung            CHF 1'200.00      150.–",
            "Verbrauch 1250 Liter, Zähler 4711 Wasser",
            "Total                       Fr. 22'203.20",
        ])
        XCTAssertEqual(found, [])
    }

    func testIBANSplitAcrossTwoPieces() {
        let head = TextLine(text: "Zahlbar bis 15.04.2026 auf IBAN CH93", rect: CGRect(x: 0.1, y: 0.5, width: 0.4, height: 0.012))
        let tail = TextLine(text: "0076 2011 6238 5295 7", rect: CGRect(x: 0.52, y: 0.5, width: 0.3, height: 0.012))
        let found = Detector().detect(pages: [[head, tail]]).map(\.text)
        XCTAssertEqual(found, ["CH93", "0076 2011 6238 5295 7"])
    }

    // MARK: French, Spanish, Italian, Dutch

    func testFrenchDocument() {
        let found = detect([
            "Madame Claire Dupont",
            "12 rue de la Paix",
            "75002 Paris",
            "N° client : 4711-0815",
            "Référence : FR-2026-0042",
            "Chère Madame Dupont,",
            "Tél. : 01 23 45 67 89   Portable : 06.12.34.56.78",
            "IBAN : FR76 3000 6000 0112 3456 7890 189",
            "Née le 12/03/1980, n° de sécurité sociale 2 80 03 75 116 005 42",
            "Titulaire du compte : Jean-Luc Martin",
        ])
        for expected in ["Claire Dupont", "12 rue de la Paix", "75002 Paris", "4711-0815", "FR-2026-0042", "Dupont",
                         "01 23 45 67 89", "06.12.34.56.78", "FR76 3000 6000 0112 3456 7890 189", "12/03/1980",
                         "2 80 03 75 116 005 42", "Jean-Luc Martin"] {
            XCTAssertTrue(found.contains(expected), "missing \(expected) in \(found)")
        }
    }

    func testSpanishDocument() {
        let found = detect([
            "Sra. María García López",
            "Calle Mayor 12, 3º B",
            "28013 Madrid",
            "N.º de cliente: 88412290",
            "DNI: 12345678Z",
            "Estimada Sra. García:",
            "Teléfono: 912 34 56 78, móvil 612 345 678",
            "IBAN ES91 2100 0418 4502 0005 1332",
            "Titular: Juan Pérez",
            "Avda. de la Constitución 8",
        ])
        for expected in ["María García López", "Calle Mayor 12, 3º B", "28013 Madrid", "88412290", "12345678Z", "García",
                         "912 34 56 78", "612 345 678", "ES91 2100 0418 4502 0005 1332", "Juan Pérez",
                         "Avda. de la Constitución 8"] {
            XCTAssertTrue(found.contains(expected), "missing \(expected) in \(found)")
        }
    }

    func testItalianDocument() {
        let found = detect([
            "Egr. Sig. Marco Rossi",
            "Via Giuseppe Garibaldi, 45",
            "20121 Milano (MI)",
            "Codice cliente: 55731-A2",
            "Codice fiscale: RSSMRC85T10F205Z",
            "Gentile Sig. Rossi,",
            "Tel. 02 12345678 - Cell. 333 123 4567",
            "IBAN IT60 X054 2811 1010 0000 0123 456",
            "Intestatario: Anna Bianchi",
            "Piazza del Duomo 1",
        ])
        for expected in ["Marco Rossi", "Via Giuseppe Garibaldi, 45", "20121 Milano (MI)", "55731-A2", "RSSMRC85T10F205Z",
                         "Rossi", "02 12345678", "333 123 4567", "IT60 X054 2811 1010 0000 0123 456", "Anna Bianchi",
                         "Piazza del Duomo 1"] {
            XCTAssertTrue(found.contains(expected), "missing \(expected) in \(found)")
        }
    }

    func testDutchDocument() {
        let found = detect([
            "De heer J. de Vries",
            "Kalverstraat 92",
            "1012 AB Amsterdam",
            "Klantnummer: 4711-0815",
            "BSN 123456782",
            "Geachte heer De Vries,",
            "Telefoon: 020 123 4567, mobiel 06-12345678",
            "IBAN NL91 ABNA 0417 1643 00 t.n.v. P. Jansen",
            "Huurder: Sanne Bakker",
            "Laan van Meerdervoort 12",
        ])
        for expected in ["J. de Vries", "Kalverstraat 92", "1012 AB Amsterdam", "4711-0815", "123456782", "De Vries",
                         "020 123 4567", "06-12345678", "NL91 ABNA 0417 1643 00", "P. Jansen", "Sanne Bakker",
                         "Laan van Meerdervoort 12"] {
            XCTAssertTrue(found.contains(expected), "missing \(expected) in \(found)")
        }
    }

    func testAmountsAreKeptInNewLanguages() {
        let found = detect([
            "Décompte de charges 2025",
            "Eau froide                  1 234,56 €      154,32 €",
            "3 place de parking             45,00 €",
            "12 mois de nettoyage        1 280,00 €",
            "Solde à payer                 375,40 €",
            "Liquidación de gastos 2025",
            "Agua y calefacción          3.912,40 €      489,05 €",
            "Plaza de garaje                45,00 €",
            "Total a pagar                 375,40 €",
            "Rendiconto spese 2025",
            "Riscaldamento               9.640,80 €    1.205,10 €",
            "Corso di manutenzione 2025    120,00 €",
            "Totale da pagare              375,40 €",
            "Afrekening servicekosten 2025",
            "Schoonmaak                € 1.280,00      € 160,00",
            "Periode 01-01-2025 t/m 31-12-2025",
            "Totaal te betalen             € 375,40",
        ])
        XCTAssertEqual(found, [])
    }

    // MARK: Over-redaction found in real sample bills

    func testOrdinaryWordsAreNotNames() {
        let found = detect([
            "Preis pro Einheit",
            "Alle Preise inklusive Mehrwertsteuer",
            "Tarif Gamma",
            "Netz",
            "Netznutzung Arbeit",
            "Mein Konto",
            "Bitte beachten Sie die Frist",
            "Bei Fragen helfen wir gerne",
            "Kleines Lexikon zur EEG Umlage",
            "Unser Service für Sie",
            "Neuer Abschlag ab Januar",
        ])
        XCTAssertEqual(found, [])
    }

    func testTownIsNotANameElsewhere() {
        // "Sitz München" stands above an address in a letter footer; the town is known from the postcode.
        let found = detect(["Sitz München", "Emmy-Noether-Straße 2", "80992 München"])
        XCTAssertEqual(found, ["Emmy-Noether-Straße 2", "80992 München"])
    }

    func testStreetWithoutSpaceBeforeNumber() {
        XCTAssertEqual(detect(["Lieferstelle: Musterweg1, 86150 Augsburg"]), ["Musterweg1", "86150 Augsburg"])
    }

    func testNextLabelIsNotTheValue() {
        let found = detect(["Kundennummer Rechnungsnummer 0000000000"])
        XCTAssertEqual(found, ["0000000000"])
    }
}
