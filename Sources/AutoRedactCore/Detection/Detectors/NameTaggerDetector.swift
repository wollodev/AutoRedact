import Foundation
import NaturalLanguage

/// Finds full names with the small name tagger of the system, which knows many first and last names.
/// It is the fallback for devices without the larger language model (see `SuggestedNameDetector`).
///
/// The tagger sees only short pieces of text and often takes ordinary words for names ("Preis", "Netz",
/// "Mein Konto"). So a guess only counts when it looks like a first and last name: at least two words,
/// none of them an ordinary or grammatical word. Single names are left to the rule-based detectors.
struct NameTaggerDetector: SpanDetector {
    let lexicon: Lexicon

    /// Word classes that never occur in a person's name.
    private let functionWordClasses: Set<NLTag> = [
        .determiner, .pronoun, .preposition, .conjunction, .particle, .interjection, .adverb, .verb, .number,
    ]

    func detect(in page: TextPage, hits: PageHits) {
        guard page.suggestedNames == nil else { return }
        let language = dominantLanguage(of: page)
        let tagger = NLTagger(tagSchemes: [.nameType, .lexicalClass])
        let towns = hits.towns()

        for (index, line) in page.lines.enumerated() {
            let text = line.text
            let wholeLine = text.startIndex..<text.endIndex
            tagger.string = text
            if let language { tagger.setLanguage(language, range: wholeLine) }

            var candidates: [Range<String.Index>] = []
            tagger.enumerateTags(in: wholeLine, unit: .word, scheme: .nameType,
                                 options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
                if tag == .personalName { candidates.append(range) }
                return true
            }
            for range in candidates where looksLikeFullName(text[range]) && !containsFunctionWord(range, tagger: tagger)
                && !text[range].split(separator: " ").contains(where: { towns.contains(String($0)) }) {
                hits.add(range, inLine: index, as: .name, isConfirmed: false)
            }
        }
    }

    private func looksLikeFullName(_ candidate: Substring) -> Bool {
        let words = candidate.split(separator: " ")
        return words.count >= 2
            && words.allSatisfy { $0.first?.isUppercase == true && !$0.contains(where: \.isNumber) && !lexicon.isStopWord($0) }
    }

    private func containsFunctionWord(_ range: Range<String.Index>, tagger: NLTagger) -> Bool {
        var found = false
        tagger.enumerateTags(in: range, unit: .word, scheme: .lexicalClass, options: [.omitWhitespace, .omitPunctuation]) { tag, _ in
            if let tag, functionWordClasses.contains(tag) { found = true }
            return !found
        }
        return found
    }

    /// The language that dominates the page, limited to the supported ones.
    private func dominantLanguage(of page: TextPage) -> NLLanguage? {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = lexicon.languages
        recognizer.processString(page.lines.map(\.text).joined(separator: "\n"))
        return recognizer.dominantLanguage
    }
}
