import CoreGraphics
import CoreText
import Foundation

/// The text that stays text in the exported PDF: invisible, on top of the picture of the page, so
/// that it can be selected, copied and searched. Only a PDF that has text gets one.
enum TextLayer {
    /// The words of a page's own text that a reader can see on the page.
    ///
    /// A PDF can hold text that nobody sees: white on white, behind a picture, outside the visible
    /// part. Detection reads the page as a picture and would not find personal data in such text.
    /// So a word is kept only where text recognition read about the same word at the same place.
    ///
    /// - Parameter read: The words that text recognition found on the page.
    static func visible(_ words: [TextWord], read: [TextWord]) -> [TextWord] {
        let read = read.sorted { $0.rect.minX < $1.rect.minX }.map { (rect: $0.rect, text: folded($0.text)) }
        return words.filter { word in
            // Text that runs from top to bottom would have to be drawn turned. It is rare and left out.
            guard word.text.count < 3 || word.rect.height < word.rect.width * 2,
                  !word.text.unicodeScalars.contains(where: \.properties.isEmojiPresentation) else { return false }
            let here = read.filter { $0.rect.intersects(word.rect) && word.rect.minY...word.rect.maxY ~= $0.rect.midY }
            guard !here.isEmpty else { return false }
            let text = folded(word.text)
            // Text recognition may get a letter wrong now and then: one in five.
            return distance(of: text, toPartOf: here.flatMap(\.text)) <= text.count / 5
        }
    }

    /// The letters and digits of a text, without case and accents: what two readings of a word are compared by.
    static func folded(_ text: String) -> [Character] {
        Array(text.precomposedStringWithCompatibilityMapping
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber })
    }

    /// How many characters have to be changed, added or removed so that `word` stands somewhere in `text`.
    static func distance(of word: [Character], toPartOf text: [Character]) -> Int {
        guard !text.isEmpty else { return word.count }
        // One row of the usual table of edit distances. The word may start anywhere in the text for free.
        var row = [Int](repeating: 0, count: text.count + 1)
        for (index, character) in word.enumerated() {
            var diagonal = row[0]
            row[0] = index + 1
            for column in 1...text.count {
                let above = row[column]
                row[column] = min(diagonal + (character == text[column - 1] ? 0 : 1), above + 1, row[column - 1] + 1)
                diagonal = above
            }
        }
        return row.min() ?? word.count
    }

    /// Whether a black box hides part of a word. A box that only touches the edge of a word hides
    /// none of its letters: the boxes are a little larger than the text they cover.
    ///
    /// Both rectangles are in points. A word's box is as high as its line of text.
    static func hides(_ box: CGRect, _ word: CGRect) -> Bool {
        let overlap = box.intersection(word)
        return !overlap.isNull && overlap.height > word.height * 0.25 && overlap.width > word.height * 0.1
    }

    /// Writes the words of a page into a PDF without painting them, each one stretched over the
    /// place where it stands in the picture. Words that a black box hides are left out.
    ///
    /// - Parameters:
    ///   - words: Words with normalized boxes (top-left origin), as in `PageImage.selectableText`.
    ///   - redactions: The normalized boxes that are blacked out on this page.
    ///   - box: The page in the PDF, in points.
    static func draw(_ words: [TextWord], except redactions: [CGRect], in pdf: CGContext, box: CGRect) {
        func points(_ rect: CGRect) -> CGRect {
            CGRect(x: box.minX + rect.minX * box.width, y: box.minY + (1 - rect.maxY) * box.height,
                   width: rect.width * box.width, height: rect.height * box.height)
        }
        let redactions = redactions.map(points)
        let font = CTFontCreateWithName("Helvetica" as CFString, 1, nil)
        let heightPerPoint = CTFontGetAscent(font) + CTFontGetDescent(font)

        pdf.saveGState()
        pdf.setTextDrawingMode(.invisible)
        for word in words {
            let rect = points(word.rect)
            guard !redactions.contains(where: { hides($0, rect) }) else { continue }
            // As high as the word's box, so that a selection in the PDF covers the word in the picture.
            let sized = CTFontCreateCopyWithAttributes(font, rect.height / heightPerPoint, nil, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: word.text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): sized]))
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            guard width > 0 else { continue }
            pdf.saveGState()
            pdf.translateBy(x: rect.minX, y: rect.minY + CTFontGetDescent(sized))
            pdf.scaleBy(x: rect.width / CGFloat(width), y: 1)
            pdf.textPosition = .zero
            CTLineDraw(line, pdf)
            pdf.restoreGState()
        }
        pdf.restoreGState()
    }
}
