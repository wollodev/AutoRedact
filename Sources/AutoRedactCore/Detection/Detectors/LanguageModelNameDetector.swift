import Foundation
import NaturalLanguage

/// Finds names with the on-device language model, which knows many first and last names.
struct LanguageModelNameDetector: SpanDetector {
    let lexicon: Lexicon

    func detect(in page: TextPage, hits: PageHits) {
        let language = dominantLanguage(of: page)
        let tagger = NLTagger(tagSchemes: [.nameType])

        for (index, line) in page.lines.enumerated() {
            let text = line.text
            tagger.string = text
            if let language { tagger.setLanguage(language, range: text.startIndex..<text.endIndex) }
            tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                                 options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
                if tag == .personalName, looksLikeName(text[range]) {
                    hits.add(range, inLine: index, as: .name)
                }
                return true
            }
        }
    }

    private func looksLikeName(_ candidate: Substring) -> Bool {
        candidate.count >= 3 && candidate.first?.isUppercase == true && !candidate.contains(where: \.isNumber)
            && !candidate.split(separator: " ").contains(where: { lexicon.isStopWord($0) })
    }

    /// The language that dominates the page, limited to the supported ones.
    private func dominantLanguage(of page: TextPage) -> NLLanguage? {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = lexicon.languages
        recognizer.processString(page.lines.map(\.text).joined(separator: "\n"))
        return recognizer.dominantLanguage
    }
}
