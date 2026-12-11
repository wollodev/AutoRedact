import CoreGraphics

/// A page as shades of grey, to see where the ink of a piece of text really is.
///
/// Text recognition reports the box of a word only roughly: often with room above or below it, and
/// on a photo sometimes reaching into the next line. The ink itself says where the word begins and ends.
struct InkMap {
    let width: Int, height: Int
    /// One byte per pixel, row by row from the top: 0 is black, 255 is white.
    let pixels: [UInt8]

    init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height)
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    /// The image in grey. With `longerSide`, scaled down so that its longer side has that many pixels.
    init?(_ image: CGImage, longerSide: Int? = nil) {
        let scale = min(1, longerSide.map { CGFloat($0) / CGFloat(max(image.width, image.height, 1)) } ?? 1)
        let width = Int((CGFloat(image.width) * scale).rounded()), height = Int((CGFloat(image.height) * scale).rounded())
        guard width > 0, height > 0 else { return nil }
        // White underneath, for images with transparent parts.
        var pixels = [UInt8](repeating: 255, count: width * height)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard isDrawn else { return nil }
        self.init(width: width, height: height, pixels: pixels)
    }

    /// The box of a piece of text, fitted to its ink: without the empty room and without what belongs
    /// to the line above or below, and with the strokes that text recognition cut off. `box` is
    /// normalized with the origin at the top left.
    ///
    /// The ink decides only where it is clear. Where it is not (hardly any contrast, ink that runs on
    /// beyond the box, a result that would be much smaller), the box stays as it is on that side or as
    /// a whole: a box that is a little too large is better than one that leaves something readable.
    func tightened(_ box: CGRect) -> CGRect {
        // A hair of tolerance, so a box that sits exactly on a pixel edge does not grow by a pixel.
        let left = max(0, Int((box.minX * CGFloat(width) + 0.01).rounded(.down))), right = min(width, Int((box.maxX * CGFloat(width) - 0.01).rounded(.up)))
        let top = max(0, Int((box.minY * CGFloat(height) + 0.01).rounded(.down))), bottom = min(height, Int((box.maxY * CGFloat(height) - 0.01).rounded(.up)))
        let boxHeight = bottom - top
        guard right - left >= 2, boxHeight >= 4 else { return box }

        // Look a little beyond the box, for what was cut off.
        let reach = max(2, boxHeight * 3 / 10)
        let x0 = max(0, left - reach), x1 = min(width, right + reach)
        let y0 = max(0, top - reach), y1 = min(height, bottom + reach)
        guard let isInk = inkTest(x0..<x1, y0..<y1) else { return box }

        // How much ink each row holds, in the columns of the box.
        var rowInk = [Int](repeating: 0, count: y1 - y0)
        pixels.withUnsafeBufferPointer { pixels in
            for y in y0..<y1 {
                var count = 0
                for x in left..<right where isInk(pixels[y * width + x]) { count += 1 }
                rowInk[y - y0] = count
            }
        }
        // The rows with ink form bands. A small gap does not end a band: the dots of an "ä" or an "i"
        // belong to the letters below them. The gap to the next line is larger.
        let smallGap = max(1, boxHeight * 18 / 100)
        var bands: [Range<Int>] = []
        var gap = 0
        for (row, ink) in rowInk.enumerated() {
            guard ink > 0 else { gap += 1; continue }
            if let last = bands.last, gap <= smallGap {
                bands[bands.count - 1] = last.lowerBound..<row + 1
            } else {
                bands.append(row..<row + 1)
            }
            gap = 0
        }
        // The band with the most ink in the box is the text. It must hold most of that ink and lie
        // across the middle of the box, or the box holds something else than one line of text.
        let boxRows = (top - y0)..<(bottom - y0)
        func inkInBox(_ rows: Range<Int>) -> Int { rowInk[rows.clamped(to: boxRows)].reduce(0, +) }
        guard let band = bands.max(by: { inkInBox($0) < inkInBox($1) }) else { return box }
        let middle = (top - y0 + boxHeight * 2 / 5)..<(top - y0 + boxHeight * 3 / 5 + 1)
        guard inkInBox(band) > 0, inkInBox(band) * 100 >= inkInBox(boxRows) * 55, band.overlaps(middle) else { return box }

        // A band that runs up to where the search ended has no clear end there: the box keeps its own.
        var newTop = band.lowerBound + y0, newBottom = band.upperBound + y0
        if newTop == y0, y0 > 0 { newTop = top }
        if newBottom == y1, y1 < height { newBottom = bottom }
        guard newBottom > newTop, (newBottom - newTop) * 100 >= boxHeight * 40 else { return box }

        // Left and right: which columns hold ink, in the rows of the text.
        var columnHasInk = [Bool](repeating: false, count: x1 - x0)
        pixels.withUnsafeBufferPointer { pixels in
            for y in newTop..<newBottom {
                for x in x0..<x1 where isInk(pixels[y * width + x]) { columnHasInk[x - x0] = true }
            }
        }
        var newLeft = left, newRight = right
        if columnHasInk[left - x0] {
            // The box cuts through a stroke: follow it outwards to its end.
            var x = left
            while x > x0, columnHasInk[x - 1 - x0] { x -= 1 }
            if !(x == x0 && x0 > 0) { newLeft = x }
        } else {
            while newLeft < right - 1, !columnHasInk[newLeft - x0] { newLeft += 1 }
        }
        if columnHasInk[right - 1 - x0] {
            var x = right
            while x < x1, columnHasInk[x - x0] { x += 1 }
            if !(x == x1 && x1 < width) { newRight = x }
        } else {
            while newRight > newLeft + 1, !columnHasInk[newRight - 1 - x0] { newRight -= 1 }
        }
        guard newRight > newLeft else { return box }

        return CGRect(x: CGFloat(newLeft) / CGFloat(width), y: CGFloat(newTop) / CGFloat(height),
                      width: CGFloat(newRight - newLeft) / CGFloat(width), height: CGFloat(newBottom - newTop) / CGFloat(height))
    }

    /// Tells ink from paper in one part of the page, by the two groups its shades of grey fall into
    /// (Otsu's method). Paper is the group that most of the part's border belongs to, so light text
    /// on a dark ground works too. Nil where the part has no clear contrast.
    private func inkTest(_ columns: Range<Int>, _ rows: Range<Int>) -> ((UInt8) -> Bool)? {
        var histogram = [Int](repeating: 0, count: 256)
        pixels.withUnsafeBufferPointer { pixels in
            for y in rows {
                for x in columns { histogram[Int(pixels[y * width + x])] += 1 }
            }
        }
        let total = columns.count * rows.count
        let sum = histogram.enumerated().reduce(0) { $0 + $1.offset * $1.element }
        var best = (threshold: 0, spread: -1.0, darkMean: 0.0, lightMean: 0.0)
        var darkCount = 0, darkSum = 0
        for threshold in 0..<255 {
            darkCount += histogram[threshold]
            darkSum += threshold * histogram[threshold]
            let lightCount = total - darkCount
            guard darkCount > 0, lightCount > 0 else { continue }
            let darkMean = Double(darkSum) / Double(darkCount), lightMean = Double(sum - darkSum) / Double(lightCount)
            let spread = Double(darkCount) * Double(lightCount) * (darkMean - lightMean) * (darkMean - lightMean)
            if spread > best.spread { best = (threshold, spread, darkMean, lightMean) }
        }
        guard best.spread > 0, best.lightMean - best.darkMean >= 40 else { return nil }
        let threshold = UInt8(best.threshold)

        var darkOnBorder = 0, borderCount = 0
        for y in rows {
            let isEdgeRow = y == rows.lowerBound || y == rows.upperBound - 1
            for x in isEdgeRow ? Array(columns) : [columns.lowerBound, columns.upperBound - 1] {
                borderCount += 1
                if pixels[y * width + x] <= threshold { darkOnBorder += 1 }
            }
        }
        return darkOnBorder * 2 <= borderCount ? { $0 <= threshold } : { $0 > threshold }
    }
}
