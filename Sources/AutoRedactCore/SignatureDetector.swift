import CoreGraphics
import Foundation

/// Finds handwritten signatures on a page.
///
/// There is no ready-made model for signatures in the system, so this looks at the ink itself. A
/// signature is a few long, thin, curved strokes, much larger than the printed text around it, and it
/// stands where a document asks for one: next to a word like "Unterschrift" or "Signature", or below
/// the closing of a letter. Both must hold. Strokes alone would also be a logo or the curve of a
/// chart; the words alone say nothing about a form that nobody has signed yet.
public enum SignatureDetector {
    /// The signatures on one page image. `lines` is the recognized text of that page.
    public static func findings(in image: CGImage, lines: [TextLine], pageIndex: Int) -> [Finding] {
        guard let map = InkMap(image, longerSide: workingSize) else { return [] }
        return boxes(in: map, lines: lines).map {
            Finding(pageIndex: pageIndex, rect: $0, category: .signature,
                    text: NSLocalizedString("Signature", tableName: "Core", comment: "Finding"))
        }
    }

    /// Enough to see a pen stroke on a page of A4, and four times less to look through than the full page.
    private static let workingSize = 1400
    private static let lexicon = Lexicon(Vocabulary.all)

    /// The normalized boxes (top-left origin) of the signatures on a page.
    static func boxes(in map: InkMap, lines: [TextLine]) -> [CGRect] {
        let width = map.width, height = map.height
        // Everything is measured in heights of a line of printed text.
        let lineHeights = lines.map { $0.rect.height * CGFloat(height) }.sorted()
        let textHeight = max(6, lineHeights.isEmpty ? CGFloat(height) * 0.012 : lineHeights[lineHeights.count / 2])

        var ink = inkPixels(of: map, window: Int(textHeight * 2.5))
        removeStraightLines(from: &ink, width: width, height: height, longerThan: max(40, Int(textHeight * 5)))
        ink = thickened(ink, width: width, height: height)

        // Where printed text of ordinary size stands. Text recognition also reads a signature as some
        // word now and then, but as a much taller line than the text around it.
        var isText = [Bool](repeating: false, count: width * height)
        for line in lines where line.rect.height * CGFloat(height) <= textHeight * 1.6 {
            let rect = pixels(line.rect, width: width, height: height)
            for y in max(0, Int(rect.minY))..<min(height, Int(rect.maxY.rounded(.up))) {
                for x in max(0, Int(rect.minX))..<min(width, Int(rect.maxX.rounded(.up))) { isText[y * width + x] = true }
            }
        }

        let shapes = connectedShapes(in: ink, isText: isText, width: width, height: height)
        let strokes = shapes.filter { isPenStroke($0, textHeight: textHeight, width: width, height: height) }

        // The strokes of one signature: first name and surname, or a stroke that was lifted in between.
        var groups: [CGRect] = []
        for stroke in strokes.map(\.box) {
            var group = stroke
            while let index = groups.firstIndex(where: { $0.insetBy(dx: -textHeight * 2, dy: -textHeight * 0.75).intersects(group) }) {
                group = group.union(groups.remove(at: index))
            }
            groups.append(group)
        }
        // What lies right next to them belongs to them: a dot, a short stroke, a piece that broke off.
        groups = groups.map { group in
            let reach = group.insetBy(dx: -textHeight * 0.5, dy: -textHeight * 0.5)
            return shapes.filter { !$0.isMostlyText && $0.box.height <= group.height && reach.contains($0.box) }
                .reduce(group) { $0.union($1.box) }
        }

        let page = CGRect(x: 0, y: 0, width: 1, height: 1)
        return groups
            .filter { group in lines.contains { asksForSignature($0, at: group, textHeight: textHeight, width: width, height: height) } }
            .map { group in
                let padded = group.insetBy(dx: -textHeight * 0.3, dy: -textHeight * 0.3)
                return CGRect(x: padded.minX / CGFloat(width), y: padded.minY / CGFloat(height),
                              width: padded.width / CGFloat(width), height: padded.height / CGFloat(height)).intersection(page)
            }
    }

    // MARK: Ink

    /// Which pixels are ink: clearly darker than what surrounds them. Comparing with the surroundings
    /// instead of one fixed grey copes with the shadows and the uneven light of a photo.
    private static func inkPixels(of map: InkMap, window: Int) -> [Bool] {
        let width = map.width, height = map.height
        // sums[y][x] is the sum of all pixels above and to the left, so the sum of any rectangle is four look-ups.
        // Raw pointers: these loops visit every pixel, and checked array access makes them many times slower.
        let stride = width + 1
        var sums = [UInt32](repeating: 0, count: stride * (height + 1))
        var ink = [Bool](repeating: false, count: width * height)
        let half = max(8, window / 2)
        map.pixels.withUnsafeBufferPointer { pixels in
            sums.withUnsafeMutableBufferPointer { sums in
                for y in 0..<height {
                    var row: UInt32 = 0
                    for x in 0..<width {
                        row &+= UInt32(pixels[y * width + x])
                        sums[(y + 1) * stride + x + 1] = sums[y * stride + x + 1] &+ row
                    }
                }
                ink.withUnsafeMutableBufferPointer { ink in
                    for y in 0..<height {
                        let y0 = max(0, y - half), y1 = min(height, y + half + 1)
                        for x in 0..<width {
                            let x0 = max(0, x - half), x1 = min(width, x + half + 1)
                            let sum = sums[y1 * stride + x1] &- sums[y0 * stride + x1] &- sums[y1 * stride + x0] &+ sums[y0 * stride + x0]
                            // Darker than 85 % of the average around it.
                            ink[y * width + x] = UInt64(pixels[y * width + x]) &* UInt64((x1 - x0) * (y1 - y0)) &* 100 < UInt64(sum) &* 85
                        }
                    }
                }
            }
        }
        return ink
    }

    /// Takes away long straight runs of ink: the line to sign on, the borders of a table, an underline.
    /// A pen does not draw that straight. What a signature loses where it crosses such a line is little.
    private static func removeStraightLines(from ink: inout [Bool], width: Int, height: Int, longerThan limit: Int) {
        var isLine = [Bool](repeating: false, count: ink.count)
        ink.withUnsafeMutableBufferPointer { ink in
            isLine.withUnsafeMutableBufferPointer { isLine in
                for y in 0..<height {
                    var start = 0
                    for x in 0...width {
                        if x < width, ink[y * width + x] { continue }
                        if x - start >= limit { for i in start..<x { isLine[y * width + i] = true } }
                        start = x + 1
                    }
                }
                for x in 0..<width {
                    var start = 0
                    for y in 0...height {
                        if y < height, ink[y * width + x] { continue }
                        if y - start >= limit { for i in start..<y { isLine[i * width + x] = true } }
                        start = y + 1
                    }
                }
                for index in 0..<ink.count where isLine[index] { ink[index] = false }
            }
        }
    }

    /// The ink grown by one pixel on every side, which closes the small breaks in a faint pen stroke.
    private static func thickened(_ ink: [Bool], width: Int, height: Int) -> [Bool] {
        var result = ink
        ink.withUnsafeBufferPointer { ink in
            result.withUnsafeMutableBufferPointer { result in
                for y in 0..<height {
                    for x in 0..<width where ink[y * width + x] {
                        for ny in max(0, y - 1)...min(height - 1, y + 1) {
                            for nx in max(0, x - 1)...min(width - 1, x + 1) { result[ny * width + nx] = true }
                        }
                    }
                }
            }
        }
        return result
    }

    // MARK: Shapes

    /// A piece of ink that hangs together: a printed letter, a pen stroke, a logo.
    struct Shape {
        var box: CGRect
        var pixelCount = 0
        var textPixelCount = 0
        /// How far the ink spreads along its longest direction and across it. Across is next to
        /// nothing for a straight line, whichever way it runs.
        var spreadAlong = 0.0, spreadAcross = 0.0

        var isMostlyText: Bool { textPixelCount * 10 >= pixelCount * 6 }
    }

    private static func connectedShapes(in ink: [Bool], isText: [Bool], width: Int, height: Int) -> [Shape] {
        var seen = [Bool](repeating: false, count: ink.count)
        var shapes: [Shape] = []
        var stack: [Int] = []
        ink.withUnsafeBufferPointer { ink in
            isText.withUnsafeBufferPointer { isText in
                seen.withUnsafeMutableBufferPointer { seen in
                    for origin in 0..<ink.count where ink[origin] && !seen[origin] {
                        seen[origin] = true
                        stack.append(origin)
                        var minX = width, maxX = 0, minY = height, maxY = 0, count = 0, textCount = 0
                        var sumX = 0.0, sumY = 0.0, sumXX = 0.0, sumYY = 0.0, sumXY = 0.0
                        while let index = stack.popLast() {
                            let x = index % width, y = index / width
                            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                            count += 1
                            if isText[index] { textCount += 1 }
                            sumX += Double(x); sumY += Double(y)
                            sumXX += Double(x * x); sumYY += Double(y * y); sumXY += Double(x * y)
                            for ny in max(0, y - 1)...min(height - 1, y + 1) {
                                for nx in max(0, x - 1)...min(width - 1, x + 1) {
                                    let neighbour = ny * width + nx
                                    if ink[neighbour], !seen[neighbour] {
                                        seen[neighbour] = true
                                        stack.append(neighbour)
                                    }
                                }
                            }
                        }
                        var shape = Shape(box: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1), pixelCount: count, textPixelCount: textCount)
                        // The two main directions of the ink, from how its pixels are spread.
                        let n = Double(count), meanX = sumX / n, meanY = sumY / n
                        let xx = sumXX / n - meanX * meanX, yy = sumYY / n - meanY * meanY, xy = sumXY / n - meanX * meanY
                        let middle = (xx + yy) / 2, difference = ((xx - yy) * (xx - yy) / 4 + xy * xy).squareRoot()
                        shape.spreadAlong = max(0, middle + difference).squareRoot()
                        shape.spreadAcross = max(0, middle - difference).squareRoot()
                        shapes.append(shape)
                    }
                }
            }
        }
        return shapes
    }

    /// Whether a shape is a stroke of handwriting as large as a signature: clearly taller than the
    /// printed text and wider than tall, mostly empty inside, not a straight line and not printed text.
    static func isPenStroke(_ shape: Shape, textHeight: CGFloat, width: Int, height: Int) -> Bool {
        let box = shape.box
        guard box.width >= textHeight * 3, box.height >= textHeight * 1.5, box.width >= box.height * 1.2,
              box.width <= CGFloat(width) * 0.7, box.height <= min(CGFloat(height) * 0.25, textHeight * 14) else { return false }
        let fill = Double(shape.pixelCount) / Double(box.width * box.height)
        guard fill >= 0.015, fill <= 0.3 else { return false }
        guard shape.spreadAcross >= shape.spreadAlong * 0.1 else { return false }
        return !shape.isMostlyText
    }

    // MARK: Words around it

    /// Whether a line of text asks for a signature where these strokes are: a word like "Unterschrift"
    /// on the same row, directly below or above, or the closing of a letter above.
    static func asksForSignature(_ line: TextLine, at strokes: CGRect, textHeight: CGFloat, width: Int, height: Int) -> Bool {
        let text = pixels(line.rect, width: width, height: height)
        let gapAbove = strokes.minY - text.maxY, gapBelow = text.minY - strokes.maxY
        let verticalGap = max(0, gapAbove, gapBelow)
        let horizontalGap = max(0, strokes.minX - text.maxX, text.minX - strokes.maxX)
        if Regex.isMatch(lexicon.signatureWord, line.text) {
            // "Unterschrift: ~~~~" on one row, or the word under or over the signature.
            if verticalGap == 0, horizontalGap <= textHeight * 25 { return true }
            if verticalGap <= textHeight * 5, horizontalGap <= textHeight * 3 { return true }
        }
        if Regex.isMatch(lexicon.closing, line.text) {
            // The signature follows the closing, usually at the same left edge.
            return gapAbove >= -textHeight && gapAbove <= textHeight * 9
                && strokes.minX <= text.maxX + textHeight * 6 && strokes.maxX >= text.minX - textHeight * 3
        }
        return false
    }

    private static func pixels(_ rect: CGRect, width: Int, height: Int) -> CGRect {
        CGRect(x: rect.minX * CGFloat(width), y: rect.minY * CGFloat(height), width: rect.width * CGFloat(width), height: rect.height * CGFloat(height))
    }
}
