/// Finds names by the words around them: after a title ("Herr Müller", "Mme Dupont"), after a letter
/// opening ("Dear John,") or after a label ("Mieter: Petra Schneider").
struct NamePhraseDetector: SpanDetector {
    let lexicon: Lexicon

    func detect(in page: TextPage, hits: PageHits) {
        let titles = lexicon.titles
        let severalTitles = "\(titles)(?:\\s+(?:\(lexicon.nameConnectors)\\s+)?\(titles))*(?:\\s+\(Patterns.academicDegree))*"
        let patterns = [
            // "Herr Müller", "Herr und Frau Müller", "Herrn Dr. med. Max Mustermann"
            "\\b\(severalTitles)\\s+(\(lexicon.personName(extraWords: 2)))",
            // "Dear John,", "Geachte heer Jansen,", "Estimado Sr. García:"
            "\\b\(lexicon.greetings)(?:\\s+(?i:\(titles)))*\\s+(\(lexicon.personName(extraWords: 2)))\\s?[,:!]",
            // "Mieter: Petra Schneider", "Account holder: Mr John Smith"
            "\\b(?i:\(lexicon.nameLabels))\\s*:\\s*(?:\(titles)\\s+)*(\(lexicon.personName(extraWords: 3)))",
        ]

        for (index, line) in page.lines.enumerated() {
            for pattern in patterns {
                for range in Regex.matches(pattern, in: line.text, group: 1) {
                    if let name = NameCandidate.cleaned(range, in: line.text, lexicon: lexicon) {
                        hits.add(name, inLine: index, as: .name)
                    }
                }
            }
        }
    }
}
