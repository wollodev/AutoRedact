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
