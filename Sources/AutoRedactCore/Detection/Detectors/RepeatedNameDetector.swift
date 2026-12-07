/// Redacts a name everywhere once it has been found somewhere, across all pages:
/// "Herr Bergmann" in the letter text after "Maximilian Bergmann" in the address block.
struct RepeatedNameDetector {
    let lexicon: Lexicon
    /// Shorter words are too likely to be ordinary words.
    private let minimumLength = 4

    func detect(in pages: [TextPage], hits: [PageHits]) {
        let names = knownNameWords(in: pages, hits: hits)
        guard !names.isEmpty else { return }
        let anyKnownName = #"(?<![\p{L}\d])"# + Regex.anyOf(words: names.sorted()) + #"(?![\p{L}\d])"#

        for (page, pageHits) in zip(pages, hits) {
            for (index, line) in page.lines.enumerated() {
                for range in Regex.matches(anyKnownName, in: line.text) {
                    pageHits.add(range, inLine: index, as: .name)
                }
            }
        }
    }

    private func knownNameWords(in pages: [TextPage], hits: [PageHits]) -> Set<String> {
        var names = Set<String>()
        for (page, pageHits) in zip(pages, hits) {
            for (index, line) in page.lines.enumerated() {
                for hit in pageHits.hits(inLine: index) where hit.category == .name {
                    for word in line.text[hit.range].split(whereSeparator: { !$0.isLetter && $0 != "-" }) {
                        if word.count >= minimumLength, word.first?.isUppercase == true, !lexicon.isStopWord(word) {
                            names.insert(String(word))
                        }
                    }
                }
            }
        }
        return names
    }
}
