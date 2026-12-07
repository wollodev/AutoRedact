/// Finds an IBAN that OCR returned as two pieces on the same row:
/// "... IBAN CH93" and "0076 2011 6238 5295 7".
struct SplitIBANDetector: SpanDetector {
    private let head = #"\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{4}){0,6}\s*$"#
    private let tail = #"^\s*[A-Z0-9]{4}(?:\s?[A-Z0-9]{4})*(?:\s?[A-Z0-9]{1,3})?(?![A-Za-z0-9])"#
    /// The shortest and longest IBANs in use have 15 and 34 characters.
    private let validLength = 15...34

    func detect(in page: TextPage, hits: PageHits) {
        for (index, line) in page.lines.enumerated() {
            guard let headRange = Regex.firstMatch(head, in: line.text),
                  let neighbor = page.nearestLine(.right, of: index),
                  let tailRange = Regex.firstMatch(tail, in: page.lines[neighbor].text) else { continue }
            let joined = line.text[headRange] + page.lines[neighbor].text[tailRange]
            guard validLength.contains(joined.filter { $0.isLetter || $0.isNumber }.count) else { continue }
            hits.add(headRange, inLine: index, as: .bank)
            hits.add(tailRange, inLine: neighbor, as: .bank)
        }
    }
}
