import Foundation

/// Named regular-expression building blocks shared by the languages and detectors.
/// Raw strings (`#"..."#`) are used throughout, so backslashes are written as in any regex reference.
enum Patterns {
    // MARK: Names

    /// A capitalized word as it appears in a name: "Müller", "O'Connor", "García-López".
    static let nameWord = #"\p{Lu}[\p{L}'’\-]+"#

    /// Lowercase particles inside a name: "van der", "de la", "von".
    static let nameParticle = #"(?:(?:de la|de los|de las|van der|van den|van de|von der|von|van|den|ter|ten|del|della|dello|di|da|du|de|le|la)\s+)"#

    /// A single word that may stand between the words of a name: a particle or an initial ("de", "A.").
    static let particleOrInitial = #"(?:\p{Lu}\.?|de|la|los|las|van|der|den|von|ter|ten|del|della|dello|di|da|du|le)"#

    /// Initials in front of a surname: "J." or "J.P.".
    static let initials = #"(?:\p{Lu}\.\s?){1,3}"#

    /// Academic degrees that may stand between a title and the name: "Dr. med. Max Mustermann".
    static let academicDegree = #"(?:med\.|jur\.|phil\.|rer\.\s?nat\.|Dipl\.-Ing\.|Ing\.|Mag\.)"#

    /// A full name alone on a line, as in an address block: "Urs Brunner", "J. de Vries".
    static let nameOnlyLine = #"^\s*(\#(initials)\#(nameParticle)?\#(nameWord)(?:\s+\#(nameParticle)?\#(nameWord)){0,2}"#
        + #"|\#(nameParticle)?\#(nameWord)(?:\s+\#(nameParticle)?\#(nameWord)){1,3})\s*$"#

    // MARK: Numbers and dates

    /// The value after a label such as "Customer no.": letters, digits and separators, e.g. "4711-0815" or "VK 99812".
    static let labeledNumber = #"[A-Za-z0-9][A-Za-z0-9\-/._]*(?: \d[A-Za-z0-9\-/._]*)*"#

    /// A phone number after a label such as "Tel.".
    static let labeledPhoneNumber = #"\+?\(?\d[\d /().\-]{5,}\d"#

    /// A calendar date: "12.03.1980", "12 March 1980", "12 de marzo de 1980", "March 12, 1980".
    static let date = #"\d{1,2}[./\-]\s?\d{1,2}[./\-]\s?\d{2,4}"#
        + #"|\d{1,2}(?:st|nd|rd|th|er)?\.?\s(?:de\s)?\p{L}+\s(?:de\s)?(?:19|20)\d{2}(?!\d)"#
        + #"|\p{Lu}\p{L}+\s\d{1,2},?\s(?:19|20)\d{2}(?!\d)"#

    private static let amountOrDate = #"^(?:(?:[€$£]|CHF|Fr\.|EUR)\s?)?(?:"#
        + #"-?\d{1,3}(?:[.,'’   ]\d{3})*[.,]\d{1,2}"#      // 1.234,56  1,234.56  1'234.50  1 234,56
        + #"|-?\d+[.,]\d{1,2}"#                                      // 12,50
        + #"|-?\d{1,3}(?:[.'’]\d{3})*\.[-–—]{1,2}"#                  // 120.–
        + #"|\d{1,2}[./]\d{1,2}[./]\d{2,4}|\d{4}-\d{2}-\d{2}"#       // dates
        + #")\s?(?:€|EUR|Euro|USD|GBP|CHF|Fr\.|\$|£)?$"#

    /// Amounts and dates are never redacted, even after a label that usually introduces an ID.
    static func isAmountOrDate(_ text: some StringProtocol) -> Bool {
        Regex.isMatch(amountOrDate, String(text))
    }

    private static let unit = #"(?:€|EUR|Euro|euros?|CHF|USD|GBP|Fr\.|%|kWh|kW|MWh|m²|m³|m2|m3|Smc|Std\.|hrs?\b|h\b|ct\b|U/l)"#
    private static let amountsAndDates = #"(?:[€$£]|CHF|EUR)\s?-?\d[\d.,'’   ]*\d"#              // CHF 1'184.70  £1,381.62
        + #"|-?\d[\d.'’   ]*,\d{1,2}(?!\d)(?:\s?\#(unit))?"#                                 // 9.600,00 euro  12,50
        + #"|-?\d[\d,'’]*\.\d{2}(?!\d)(?:\s?\#(unit))?"#                                        // 1,381.62  49.80
        + #"|\d[\d.,'’]*\s?\#(unit)"#                                                             // 21 %  2.845 kWh
        + #"|\#(date)|\d{4}-\d{2}-\d{2}"#

    /// Where amounts, quantities and dates stand in a line. They stay visible, so nothing a model
    /// proposes may touch them.
    static func amountsAndDates(in text: String) -> [Range<String.Index>] {
        Regex.matches(amountsAndDates, in: text)
    }

    // MARK: Addresses

    /// A house number as used in German and Dutch addresses: "7a", "12-14", "263-A", and the Austrian
    /// staircase and door forms "12/3/7" and "12, Stiege 2, Top 7". Never the start of an amount.
    static let houseNumber = #"\d{1,4}(?:\s?[a-zA-Z](?![a-zA-Z])|-[A-Za-z]{1,2}(?![a-zA-Z]))?"#
        + #"(?:\s?[-–/]\s?\d{1,4}(?:\s?[a-zA-Z](?![a-zA-Z]))?){0,3}(?![.,'’]?\d)(?![a-zA-Z])"#
        + #"(?:,?\s(?:Stiege|Stg\.|Top|Tür|Türe)\s?\d{1,3}[a-zA-Z]?)*"#

    private static let romanceParticle = #"(?:de la|de los|de las|des|del|della|delle|dello|dei|degli|de|du|di|da|la|le|les|los|las|el|il|lo|et|y|e|à|a|al|aux|sur|sous|en)"#

    /// One word of a French, Spanish or Italian street name, with the particles in front of it:
    /// "Paix", "de la Paix", "d'Italie", "8" (as in "rue du 8 Mai").
    private static let romanceStreetWord = #"(?:(?:\#(romanceParticle)\s+|[dl]['’])*(?:\p{Lu}[\p{L}'’\-.]*|\d{1,2}(?=\s\p{L})))"#

    /// The name part of a French, Spanish or Italian street. It always ends in a capitalized word,
    /// so ordinary phrases like "place de parking" do not match.
    static let romanceStreetName = #"\#(romanceStreetWord)(?:\s+\#(romanceStreetWord)){0,4}"#

    /// A town name: "Köln", "Frankfurt am Main", "Aix-en-Provence", "San Sebastián de los Reyes", "PARIS".
    static let town = #"(?:(?:Bad|Sankt|St\.|Neu|Alt|Groß|Gross|Klein|Hohen|Ober|Unter|Saint|Sainte|San|Santa|Santo|Sant|Le|La|Les|El|Los|Las|Il)\s)?"#
        + #"(?:\p{Lu}\p{Ll}[\p{L}'’]*|\p{Lu}{4,})(?:-\p{L}[\p{L}'’]*)*"#      // "Köln" or, in capitals, at least four letters
        + #"(?:\s(?:am|an der|im|bei|ob der|vor der|in der|sur|sous|lès|en|de|del|de la|de los|de las|di|della)\s\p{Lu}[\p{L}'’]+(?:-\p{L}[\p{L}'’]*)*)?"#

    /// Five-digit postcode and town, as in Germany, France, Spain and Italy: "50667 Köln",
    /// "75002 Paris", "28013 Madrid", "00184 Roma (RM)".
    static let fiveDigitPostcodeAndTown = #"(?<![\d.,'’])(?:(?:D|DE|F|FR|E|ES|I|IT)-\s?)?\d{5}\s+\#(town)"#
        + #"(?:\s(?:CEDEX|Cedex)(?:\s\d{1,2})?)?(?:\s\([A-Z]{2}\)|\s[A-Z]{2}(?=\s*$))?"#

    /// Four-digit postcode and town, as in Austria, Switzerland, Belgium and Luxembourg: "8001 Zürich",
    /// "A-1060 Wien". Four digits are often years or amounts, so `ShortPostcodeDetector` checks the context.
    static let fourDigitPostcodeAndTown = #"(?<![\d.,'’/\-])(?:(?:A|AT|CH|FL|LI|B|BE|L|LU)-\s?)?\d{4}\s+\#(town)"#
}
