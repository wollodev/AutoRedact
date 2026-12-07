import Foundation

/// Finds four-digit postcodes with their town, as used in Austria, Switzerland, Belgium and Luxembourg.
///
/// "2025 Zürich" could just as well be a year in front of a company name, so a match only counts in an
/// address context: after or below a street, with a country prefix, or alone on a line.
struct ShortPostcodeDetector: SpanDetector {
    let lexicon: Lexicon
    /// Four-digit numbers in this range are far more often years than postcodes.
    private let years = 1900...2099

    func detect(in page: TextPage, hits: PageHits) {
        for (index, line) in page.lines.enumerated() {
            for range in Regex.matches(Patterns.fourDigitPostcodeAndTown, in: line.text) {
                let match = line.text[range]
                guard RuleCheck.townIsNoStopWord(match, lexicon) else { continue }
                if isAddressContext(match, at: range, inLine: index, of: page, hits: hits) {
                    hits.add(range, inLine: index, as: .address)
                }
            }
        }
    }

    private func isAddressContext(_ match: Substring, at range: Range<String.Index>, inLine index: Int,
                                  of page: TextPage, hits: PageHits) -> Bool {
        let text = page.lines[index].text
        let hasCountryPrefix = match.first?.isLetter == true
        let followsStreet = hits.hits(inLine: index).contains { hit in
            hit.category == .address && hit.range.upperBound <= range.lowerBound
                && text.distance(from: hit.range.upperBound, to: range.lowerBound) <= 3
        }
        let isBelowAddress = page.nearestLine(.above, of: index).map { hits.addressShare(ofLine: $0) >= 0.6 } ?? false
        let isAloneOnLine = text.trimmingCharacters(in: .whitespaces).count <= match.count + 1
        let number = Int(match.drop(while: { !$0.isNumber }).prefix(4)) ?? 0
        return hasCountryPrefix || followsStreet || isBelowAddress || (isAloneOnLine && !years.contains(number))
    }
}
