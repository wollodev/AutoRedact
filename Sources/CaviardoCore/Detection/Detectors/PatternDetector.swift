/// Finds fixed formats that are sensitive wherever they appear: IBANs, e-mail addresses, phone numbers,
/// national ID numbers, street addresses. The formats come from the vocabularies.
struct PatternDetector: SpanDetector {
    let lexicon: Lexicon

    func detect(in page: TextPage, hits: PageHits) {
        for (index, line) in page.lines.enumerated() {
            for rule in lexicon.rules {
                for range in Regex.matches(rule.pattern, in: line.text, group: rule.group) {
                    if let isValid = rule.isValid, !isValid(line.text[range], lexicon) { continue }
                    hits.add(range, inLine: index, as: rule.category)
                }
            }
        }
    }
}
