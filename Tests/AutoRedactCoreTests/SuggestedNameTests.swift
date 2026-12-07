@testable import AutoRedactCore
import XCTest

/// Names suggested by the system's language model. The model itself is not asked here.
final class SuggestedNameTests: XCTestCase {
    private func names(in strings: [String], suggested: [String]?) -> [String] {
        let lines = strings.enumerated().map { index, text in
            TextLine(text: text, rect: CGRect(x: 0.1, y: 0.05 + 0.03 * Double(index), width: 0.8, height: 0.02))
        }
        return Detector().analyze(pages: [lines], suggestedNames: [suggested]).findings.filter { $0.category == .name }.map(\.text)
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

    func testRowsShownToTheModel() {
        let detector = Detector()
        let lines = ["Stadtwerke Lindental GmbH", "Jahresabrechnung Strom 2025", "Aufsichtsrat: Ulrich Längle", "Nachzahlung 115,96 €",
                     "Directrice : Mme Camille de la Tour"].enumerated().map { index, text in
            TextLine(text: text, rect: CGRect(x: 0.1, y: 0.05 + 0.03 * Double(index), width: 0.8, height: 0.02))
        }
        XCTAssertEqual(detector.rowsThatMayNameAPerson(on: lines),
                       "Aufsichtsrat: Ulrich Längle\nDirectrice : Mme Camille de la Tour")
    }

    func testLongTextIsSplitAtLineEnds() {
        let text = (1...200).map { "Zeile \($0) mit etwas Text darin" }.joined(separator: "\n")
        let parts = SystemNameModel.parts(of: text)
        XCTAssertGreaterThan(parts.count, 1)
        XCTAssertTrue(parts.allSatisfy { $0.count <= 3600 })
        XCTAssertEqual(parts.joined().split(separator: "\n").count, 200)
        XCTAssertEqual(SystemNameModel.parts(of: "  \n"), [])
        XCTAssertEqual(SystemNameModel.halves(of: "a\nb\nc"), ["a", "b\nc"])
        XCTAssertEqual(SystemNameModel.halves(of: "a"), [])
    }
}
