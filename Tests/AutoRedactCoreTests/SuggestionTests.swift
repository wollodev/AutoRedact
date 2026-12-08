@testable import AutoRedactCore
import XCTest

/// What the detector does with the suggestions of a model. No model is asked here.
final class SuggestionTests: XCTestCase {
    private func lines(_ strings: [String]) -> [TextLine] {
        strings.enumerated().map { index, text in
            TextLine(text: text, rect: CGRect(x: 0.1, y: 0.05 + 0.03 * Double(index), width: 0.8, height: 0.02))
        }
    }

    private func names(in strings: [String], suggested: [String]?) -> [String] {
        let suggestions = suggested.map { $0.map { Suggestion($0, .name) } }
        return Detector().analyze(pages: [lines(strings)], suggestions: [suggestions]).findings.filter { $0.category == .name }.map(\.text)
    }

    /// The findings as "category text", with the given suggestions and nothing from the rules that was there anyway.
    private func added(by suggestions: [Suggestion], in strings: [String]) -> [String] {
        let detector = Detector()
        let before = Set(detector.analyze(pages: [lines(strings)], suggestions: [[]]).findings.map { "\($0.category.rawValue) \($0.text)" })
        return detector.analyze(pages: [lines(strings)], suggestions: [suggestions]).findings
            .map { "\($0.category.rawValue) \($0.text)" }.filter { !before.contains($0) }.sorted()
    }

    func testSuggestedFullNameIsRedacted() {
        let footer = ["Aufsichtsrat: Ulrich Längle (Vorsitzender), Geschäftsführung: Eva Weber"]
        XCTAssertEqual(names(in: footer, suggested: []), [])
        XCTAssertEqual(names(in: footer, suggested: ["Ulrich Längle", "Dr. Eva Weber"]), ["Ulrich Längle", "Eva Weber"])
    }

    func testOnlyFullNamesCount() {
        let lines = ["Ihr Tarif Musterstrom Privat gilt im Netz der Stadtwerke Trenton", "Preis je Einheit", "Gamma-GT 28 U/l"]
        let guesses = ["Musterstrom", "Trenton", "Preis", "Gamma", "Musterstrom Privat 12", "Ihr Tarif", "Netz der Stadtwerke"]
        XCTAssertEqual(names(in: lines, suggested: guesses), [])
    }

    func testInventedNamesAreIgnored() {
        XCTAssertEqual(names(in: ["Abschlag ab März 92,00 €"], suggested: ["Klaus Peter", "Maria Schmidt"]), [])
    }

    func testNameWrittenApartIsFound() {
        let found = names(in: ["zwischen Gerhard und Ilse Brandt und der Hausverwaltung"], suggested: ["Gerhard Brandt", "Ilse Brandt"])
        XCTAssertTrue(found.contains("Gerhard"), "\(found)")
        XCTAssertTrue(found.contains("Ilse Brandt"), "\(found)")
    }

    func testNameWithInitialAndParticle() {
        XCTAssertEqual(names(in: ["Director Stefanie A. Brand signed for J. van der Berg"],
                             suggested: ["Stefanie A. Brand", "J. van der Berg", "Director"]),
                       ["Stefanie A. Brand"])
    }

    func testInitialAndSurnameCountAsFullName() {
        XCTAssertEqual(names(in: ["20 Jan Transfer to S Bennett 250.00"], suggested: ["S Bennett"]), ["S Bennett"])
    }

    func testSuggestedNamesAreNotRepeatedElsewhere() {
        // "Weber" alone is a common word in company names; a guess of the model must not spread.
        let found = names(in: ["Kontakt Eva Weber im Büro", "Weber Grill GmbH liefert am Montag"], suggested: ["Eva Weber"])
        XCTAssertEqual(found, ["Eva Weber"])
    }

    func testSuggestedAddressBankContactAndNumbers() {
        let text = ["Bitte senden Sie die Unterlagen an Wiesengrund 8 in Kiel.",
                    "Überweisung auf 7731 1782 20 bei der Sparkasse, Rückruf unter 5550142",
                    "Bitte nennen Sie stets TQ-2026-014 und 88213-B."]
        let found = added(by: [Suggestion("Wiesengrund 8", .address), Suggestion("7731 1782 20", .bank), Suggestion("5550142", .contact),
                               Suggestion("TQ-2026-014", .id), Suggestion("88213-B", .id)], in: text)
        XCTAssertEqual(found, ["address Wiesengrund 8", "bank 7731 1782 20", "contact 5550142", "id 88213-B", "id TQ-2026-014"])
    }

    func testAmountsDatesAndWordsAreNeverRedactedOnAModelsWord() {
        let text = ["Nachzahlung 375,40 € fällig am 15.04.2026, Verbrauch 2.845 kWh", "Kiel, 2. Februar 2026", "Seite 2 von 5",
                    "Total due $49.80 by 03/05/2026", "Kundenservice Stadtwerke", "Zählerstand 47,221 am 09-01", "Grundpreis 125 Tage"]
        let guesses = [Suggestion("375,40 €", .id), Suggestion("375,40", .bank), Suggestion("15.04.2026", .id), Suggestion("2.845 kWh", .id),
                       Suggestion("2. Februar 2026", .id), Suggestion("Kiel", .address), Suggestion("2", .id), Suggestion("$49.80", .contact),
                       Suggestion("03/05/2026", .address), Suggestion("Kundenservice", .contact), Suggestion("Stadtwerke", .id),
                       Suggestion("47,221", .id), Suggestion("09-01", .id), Suggestion("2026", .id), Suggestion("125 Tage", .address),
                       Suggestion("375,40 € fällig", .address), Suggestion("am 15.04.2026, Verbrauch", .id)]
        XCTAssertEqual(added(by: guesses, in: text), [])
    }

    func testDatesInEveryFormAreNeverRedactedOnAModelsWord() {
        let text = ["Leistungszeitraum: Januar 2026", "Abrechnungsmonat 01/2026", "Heizperiode 2025/2026", "Erstellt am 2026-01-14 um 09:41:22",
                    "Wertstellung 05.01.", "Statement period 1 Jan 2026 to 31 Jan 2026", "Datum: 14.0l.2026", "Bis Dez. 2025", "Köln, 11 Dez. 2025",
                    "Fecha: 14 de enero de 2026", "Q3 2025", "Stand 14. Januar"]
        let guesses = [Suggestion("Januar 2026", .id), Suggestion("01/2026", .id), Suggestion("01/2026", .contact), Suggestion("2025/2026", .id),
                       Suggestion("2026-01-14", .contact), Suggestion("09:41:22", .id), Suggestion("2026-01-14 um 09:41:22", .bank),
                       Suggestion("05.01.", .id), Suggestion("1 Jan 2026", .address), Suggestion("31 Jan 2026", .id), Suggestion("14.0l", .id),
                       Suggestion("14.0l.2026", .id), Suggestion("Bis Dez", .name), Suggestion("11 Dez", .address), Suggestion("Köln, 11 Dez. 2025", .address),
                       Suggestion("14 de enero de 2026", .id), Suggestion("Q3 2025", .id), Suggestion("14. Januar", .address)]
        XCTAssertEqual(added(by: guesses, in: text), [])
    }

    func testWhatStandsBesideADateIsStillRedacted() {
        // The model marks too much. The date is cut out, and so are the small words left over next to it.
        let text = ["Mietverhältnis Wiesengrund 8 seit März 2022 bis 31.12.2025", "Vorgang 88213-B vom 14.01.2026", "Jan Petersen 2025 Miete"]
        let guesses = [Suggestion("Wiesengrund 8 seit März 2022", .address), Suggestion("88213-B vom 14.01.2026", .id), Suggestion("Jan Petersen", .name)]
        XCTAssertEqual(added(by: guesses, in: text), ["address Wiesengrund 8", "id 88213-B", "name Jan Petersen"])
    }

    func testSenderLineIsTakenApart() {
        // The model calls the whole line an address. Only the street and the town are one.
        let text = ["Malerbetrieb Sonnleitner · Wiesengrund 14 · Ortsteil Kiel 3"]
        let guesses = [Suggestion("Malerbetrieb Sonnleitner · Wiesengrund 14 · Ortsteil Kiel 3", .address)]
        XCTAssertEqual(added(by: guesses, in: text), ["address Ortsteil Kiel 3", "address Wiesengrund 14"])
    }

    func testNumbersAreRedactedWhateverTheModelCallsThem() {
        // A policy number called an address, half a code, and a number with its label.
        let text = ["Bitte nennen Sie stets CA-5521-0447.", "Betrifft den Vorgang TO-7741-2290 und 756.1234.5678.97", "Gutschrift auf IBAN 7731 1782 20"]
        let guesses = [Suggestion("CA-5521-0447", .address), Suggestion("-7741-2290", .id), Suggestion("5678.97", .id), Suggestion("IBAN 7731 1782 20", .bank)]
        XCTAssertEqual(added(by: guesses, in: text), ["bank 7731 1782 20", "id CA-5521-0447", "id TO-7741-2290"])
    }

    func testPlainWordsAreNoNumberOrAddress() {
        let text = ["Nebenkostenabrechnung 2025", "Abrechnung 2024 2025", "Am Standort 2 wurde abgelesen.", "CIF B12345674", "Zählerstand 48213 kWh"]
        let guesses = [Suggestion("Nebenkostenabrechnung 2025", .id), Suggestion("2024 2025", .id), Suggestion("Abrechnung 2024", .bank),
                       Suggestion("Am Standort 2", .address), Suggestion("CIF B12345674", .address), Suggestion("48213 kWh", .id)]
        XCTAssertEqual(added(by: guesses, in: text), [])
    }

    func testSuggestionsThatAreNotInTheTextAreIgnored() {
        XCTAssertEqual(added(by: [Suggestion("DE89 3704 0044 0532 0130 00", .bank), Suggestion("Rosenweg 7a", .address)], in: ["Abschlag ab März"]), [])
    }

    func testRowsShownToTheModel() {
        let detector = Detector()
        let page = lines(["Stadtwerke Lindental GmbH", "Jahresabrechnung Strom 2025", "Aufsichtsrat: Ulrich Längle", "Nachzahlung 115,96 €",
                          "Directrice : Mme Camille de la Tour", "Kundennummer: 4711-0815", "Vorgang 88213-B vom 12.03.2026",
                          "Rückruf unter 5550142", "Verbrauch 2.845 kWh in 365 Tagen"])
        XCTAssertEqual(detector.rowsThatMayNameAPerson(on: page), "Aufsichtsrat: Ulrich Längle\nDirectrice : Mme Camille de la Tour")
        // Numbers the rules already redact, amounts, quantities, dates and years need no second look.
        XCTAssertEqual(detector.rowsWithUnexplainedNumbers(on: page), "Vorgang 88213-B vom 12.03.2026\nRückruf unter 5550142")
    }

    func testLongTextIsSplitAtLineEnds() {
        let text = (1...200).map { "Zeile \($0) mit etwas Text darin" }.joined(separator: "\n")
        let parts = SystemModel.parts(of: text)
        XCTAssertGreaterThan(parts.count, 1)
        XCTAssertTrue(parts.allSatisfy { $0.count <= 3600 })
        XCTAssertEqual(parts.joined().split(separator: "\n").count, 200)
        XCTAssertEqual(SystemModel.parts(of: "  \n"), [])
        XCTAssertEqual(SystemModel.halves(of: "a\nb\nc"), ["a", "b\nc"])
        XCTAssertEqual(SystemModel.halves(of: "a"), [])
    }
}
