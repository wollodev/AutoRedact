@testable import AutoRedactCore
import XCTest

final class InkMapTests: XCTestCase {
    private let width = 400, height = 300

    /// A white page with black rectangles, given in pixels with the origin at the top left.
    private func map(ink: [CGRect], paper: UInt8 = 255) -> InkMap {
        var pixels = [UInt8](repeating: paper, count: width * height)
        for rect in ink {
            for y in Int(rect.minY)..<Int(rect.maxY) {
                for x in Int(rect.minX)..<Int(rect.maxX) { pixels[y * width + x] = 20 }
            }
        }
        return InkMap(width: width, height: height, pixels: pixels)
    }

    private func normalized(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX / CGFloat(width), y: rect.minY / CGFloat(height), width: rect.width / CGFloat(width), height: rect.height / CGFloat(height))
    }

    private func pixels(_ rect: CGRect) -> CGRect {
        CGRect(x: (rect.minX * CGFloat(width)).rounded(), y: (rect.minY * CGFloat(height)).rounded(),
               width: (rect.width * CGFloat(width)).rounded(), height: (rect.height * CGFloat(height)).rounded())
    }

    /// A "word" of three letters, 20 pixels high.
    private let word = [CGRect(x: 100, y: 100, width: 14, height: 20), CGRect(x: 120, y: 100, width: 14, height: 20), CGRect(x: 140, y: 100, width: 14, height: 20)]
    private let wordBox = CGRect(x: 100, y: 100, width: 54, height: 20)

    func testEmptyRoomBelowIsCutOff() {
        // The box that text recognition reported reaches 16 pixels too far down.
        let rough = CGRect(x: 98, y: 97, width: 58, height: 39)
        XCTAssertEqual(pixels(map(ink: word).tightened(normalized(rough))), wordBox)
    }

    func testTheNextLineIsLeftOut() {
        // The box reaches into the line below, whose letters start 12 pixels under the word.
        let nextLine = [CGRect(x: 90, y: 132, width: 80, height: 20)]
        let rough = CGRect(x: 98, y: 97, width: 58, height: 45)
        XCTAssertEqual(pixels(map(ink: word + nextLine).tightened(normalized(rough))), wordBox)
    }

    func testDotsAboveALetterBelongToTheWord() {
        // The dots of an "ä", three pixels above the letter.
        let dots = [CGRect(x: 122, y: 93, width: 3, height: 4), CGRect(x: 129, y: 93, width: 3, height: 4)]
        let rough = CGRect(x: 98, y: 90, width: 58, height: 40)
        XCTAssertEqual(pixels(map(ink: word + dots).tightened(normalized(rough))), CGRect(x: 100, y: 93, width: 54, height: 27))
    }

    func testStrokesThatWereCutOffAreCovered() {
        // The box is too small on every side: it grows to the edge of the ink.
        let rough = CGRect(x: 103, y: 103, width: 48, height: 14)
        XCTAssertEqual(pixels(map(ink: word).tightened(normalized(rough))), wordBox)
    }

    func testInkThatRunsOnKeepsTheBoxAsItIs() {
        // A long vertical bar through the word: there is no clear end above or below.
        let bar = [CGRect(x: 120, y: 40, width: 14, height: 200)]
        let rough = CGRect(x: 98, y: 97, width: 58, height: 26)
        let fitted = pixels(map(ink: word + bar).tightened(normalized(rough)))
        XCTAssertEqual(fitted.minY, 97)
        XCTAssertEqual(fitted.maxY, 123)
    }

    func testWithoutContrastTheBoxStays() {
        let rough = normalized(CGRect(x: 98, y: 97, width: 58, height: 39))
        XCTAssertEqual(map(ink: []).tightened(rough), rough)
    }

    func testLightTextOnADarkGround() {
        var pixels = [UInt8](repeating: 30, count: width * height)
        for rect in word {
            for y in Int(rect.minY)..<Int(rect.maxY) {
                for x in Int(rect.minX)..<Int(rect.maxX) { pixels[y * width + x] = 240 }
            }
        }
        let rough = CGRect(x: 98, y: 97, width: 58, height: 39)
        XCTAssertEqual(self.pixels(InkMap(width: width, height: height, pixels: pixels).tightened(normalized(rough))), wordBox)
    }

    func testBoxOfAPartOfALineComesFromItsWords() {
        // Two words in a row. Text recognition reports every part of the line as high as the whole line.
        let second = word.map { $0.offsetBy(dx: 80, dy: 0) }
        let text = "abc def,"
        let rough: (Range<String.Index>) -> CGRect? = { range in
            let start = text.distance(from: text.startIndex, to: range.lowerBound), end = text.distance(from: text.startIndex, to: range.upperBound)
            // Characters are 20 pixels wide; the last word has a comma that is not ink here.
            return self.normalized(CGRect(x: 100 + start * 20, y: 90, width: (end - start) * 20, height: 44))
        }
        let line = TextRecognizer.line(text, rect: normalized(CGRect(x: 100, y: 90, width: 160, height: 44)), ink: map(ink: word + second), roughBox: rough)

        XCTAssertEqual(pixels(line.box(for: text.range(of: "abc")!)), wordBox)
        XCTAssertEqual(pixels(line.box(for: text.startIndex..<text.endIndex)), CGRect(x: 100, y: 100, width: 134, height: 20))
        // "def" without its comma: the height of the word, the width that text recognition gives.
        let part = pixels(line.box(for: text.range(of: "def")!))
        XCTAssertEqual(part.minY, 100)
        XCTAssertEqual(part.height, 20)
        XCTAssertEqual(part.minX, 180)
    }

    func testWordsOfALine() {
        let line = TextLine(text: "Tel. 0171 234 5678, IBAN DE89 3704 0044 (privat) 14.01.2026, 10:30", rect: CGRect(x: 0, y: 0, width: 1, height: 0.1))
        XCTAssertEqual(line.words.map(\.text), ["Tel.", "0171 234 5678,", "IBAN", "DE89 3704 0044", "(privat)", "14.01.2026,", "10:30"])
        // The words stand next to each other, in the order of the text.
        XCTAssertEqual(line.words.map(\.rect.minX), line.words.map(\.rect.minX).sorted())
    }
}
