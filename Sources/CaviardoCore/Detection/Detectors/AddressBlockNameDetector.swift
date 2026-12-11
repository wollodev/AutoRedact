/// Finds the name in an address block, where it stands on a line of its own:
/// below a lone title ("Herrn") or directly above the address.
struct AddressBlockNameDetector: SpanDetector {
    let lexicon: Lexicon

    func detect(in page: TextPage, hits: PageHits) {
        let titleAlone = "(?i)^\\s*\(lexicon.titles)\\s*$"
        let towns = hits.towns()

        for (index, line) in page.lines.enumerated() {
            let nameLine: Int?
            if Regex.isMatch(titleAlone, line.text) {
                nameLine = page.nearestLine(.below, of: index)
            } else if hits.addressShare(ofLine: index) >= 0.6 {
                nameLine = page.nearestLine(.above, of: index)
            } else {
                nameLine = nil
            }
            guard let nameLine, let range = Regex.firstMatch(Patterns.nameOnlyLine, in: page.lines[nameLine].text, group: 1) else { continue }
            let words = page.lines[nameLine].text[range].split(separator: " ")
            if !words.contains(where: { lexicon.isStopWord($0) || towns.contains(String($0)) }) {
                hits.add(range, inLine: nameLine, as: .name)
            }
        }
    }
}
