import CoreGraphics

/// One page of recognized text, plus the layout questions detectors ask about it.
struct TextPage {
    let lines: [TextLine]
    /// The names of people that the system's language model found on this page, or nil if it was not asked.
    var suggestedNames: [String]?

    enum Direction { case right, below, above }

    /// The closest line in the given direction: in the same row to the right, or directly below or above.
    /// OCR often returns the cells of a table or the lines of an address block as separate pieces.
    func nearestLine(_ direction: Direction, of index: Int) -> Int? {
        let origin = lines[index].rect
        var best: (index: Int, gap: CGFloat)?
        for (candidate, line) in lines.enumerated() where candidate != index {
            let rect = line.rect
            let gap: CGFloat
            switch direction {
            case .right:
                guard abs(rect.midY - origin.midY) < origin.height * 0.6, rect.minX >= origin.maxX - 0.005 else { continue }
                gap = rect.minX - origin.maxX
                guard gap < 0.35 else { continue }
            case .below, .above:
                guard min(rect.maxX, origin.maxX) - max(rect.minX, origin.minX) > 0 else { continue }
                gap = direction == .below ? rect.minY - origin.maxY : origin.minY - rect.maxY
                guard gap > -origin.height * 0.3, gap < origin.height * 2.5 else { continue }
            }
            if gap < (best?.gap ?? .infinity) { best = (candidate, gap) }
        }
        return best?.index
    }

    /// The lines grouped into visual rows (top to bottom, cells left to right). Table rows such as
    /// "Water   3,912.40   489.05" stay together even though OCR reads them column by column.
    func rows() -> [[Int]] {
        var rows: [[Int]] = []
        for index in lines.indices.sorted(by: { lines[$0].rect.minX < lines[$1].rect.minX }) {
            let rect = lines[index].rect
            var best: (row: Int, distance: CGFloat)?
            for (r, row) in rows.enumerated() {
                // Compare with the nearest cell to the left, which tolerates slightly skewed scans.
                let last = lines[row[row.count - 1]].rect
                let distance = abs(last.midY - rect.midY)
                if last.maxX <= rect.minX + 0.01, distance < 0.7 * max(last.height, rect.height),
                   distance < (best?.distance ?? .infinity) {
                    best = (r, distance)
                }
            }
            if let best { rows[best.row].append(index) } else { rows.append([index]) }
        }
        return rows.sorted { lines[$0[0]].rect.midY < lines[$1[0]].rect.midY }
    }
}
