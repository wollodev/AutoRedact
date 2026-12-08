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

    /// The value after a label such as "BLZ" or "Sort code": groups of digits, e.g. "370 400 44", "20-45-77"
    /// or "1162-3852.957". Never the start of an amount.
    static let bankNumber = #"\d+(?:[ \-./]\d+){0,7}(?![.,]?\d)"#

    /// A bank's BIC, always in capitals: "COBADEFFXXX", "WESTGB22".
    static let bic = #"(?-i:[A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?)(?![A-Za-z0-9])"#

    /// The fifth and sixth letter of a BIC name the country. That tells "COBADEFF" from a word in
    /// capitals such as "RECHNUNG".
    static func isBIC(_ text: some StringProtocol) -> Bool {
        let countries: Set<String> = ["AD", "AT", "AU", "BE", "BG", "CA", "CH", "CY", "CZ", "DE", "DK", "EE", "ES", "FI", "FR", "GB", "GR",
                                      "HR", "HU", "IE", "IS", "IT", "LI", "LT", "LU", "LV", "MC", "MT", "NL", "NO", "PL", "PT", "RO", "SE",
                                      "SI", "SK", "SM", "TR", "US"]
        return text.count >= 8 && countries.contains(String(text.dropFirst(4).prefix(2)))
    }

    /// A phone number after a label such as "Tel.".
    static let labeledPhoneNumber = #"\+?\(?\d[\d /().\-]{5,}\d"#

    // MARK: Dates

    private static let day = #"(?:0?[1-9]|[12]\d|3[01])"#
    private static let month = #"(?:0?[1-9]|1[0-2])"#
    private static let fullYear = #"(?:19|20)\d{2}"#
    private static let year = #"(?:\#(fullYear)|\d{2})"#
    /// Text recognition sometimes puts a space next to the dot: "14. 01. 2026".
    private static let dateSeparator = #"\s?[./\-]\s?"#
    /// Not in the middle of a longer number or code such as "0221-12-03-80".
    private static let dateStart = #"(?<![\d/\-])(?<!\d\.)"#
    private static let dateEnd = #"(?![./\-]?\d)"#

    /// A calendar date in digits: "12.03.1980", "3/12/80", "1980-03-12". The day and the month must
    /// exist, so a phone number like "01.42.68.53.00" or a sort code like "20-45-77" is not one.
    static let numericDate = dateStart + "(?:"
        + day + dateSeparator + month + dateSeparator + year        // 12.03.1980
        + "|" + month + dateSeparator + day + dateSeparator + year  // 03/12/1980, as written in the United States
        + "|" + fullYear + #"[./\-]"# + month + #"[./\-]"# + day    // 1980-03-12
        + ")" + dateEnd

    /// A calendar date with the month as a word: "12 March 1980", "12. März 1980", "12 de marzo de 1980",
    /// "March 12, 1980". `months` is an alternation of month names and their short forms.
    static func writtenDate(months: String) -> String {
        let month = monthName(months)
        return #"(?<![\p{L}\d])(?:\#(day)(?:st|nd|rd|th|er|º)?\.?\s?(?:de\s|of\s)?\#(month),?\s(?:de\s|del\s)?\#(fullYear)"#
            + #"|\#(month)\s\#(day)(?:st|nd|rd|th)?,?\s\#(fullYear))(?!\d)"#
    }

    /// Dates that do not name a single day: "March 2022", "14. Januar", "01/2026", "2025/2026", "05.01.",
    /// "Q3 2025", and times of day. Together with full dates they are everything that says when.
    static func looseDates(months: String) -> String {
        let month = monthName(months)
        return #"(?<![\p{L}\d])\#(month)\s(?:de\s|del\s)?\#(fullYear)(?!\d)"#                                  // March 2022, marzo de 2022
            + #"|(?<![\p{L}\d.,/\-])\#(day)(?:st|nd|rd|th|er|º)?\.?\s?(?:de\s|of\s)?\#(month)"#                 // 14. Januar, 3 Nov.
            + #"|\#(dateStart)\#(Patterns.month)\s?[./\-]\s?\#(fullYear)\#(dateEnd)"#                           // 01/2026, 12.2025
            + #"|(?<![\d.,/\-])\#(day)\.\s?\#(Patterns.month)\.(?!\s?\d)"#                                      // 05.01.
            + #"|(?<![\p{L}\d])(?:Q|KW|CW|Wk)\s?\d{1,2}[\s/\-]?\#(fullYear)(?!\d)"#                             // Q3 2025, KW 03/2026
            + #"|(?<![\d:.,])(?:[01]?\d|2[0-3]):[0-5]\d(?::[0-5]\d)?(?![\d:])"#                                 // 09:41, 09:41:22
            + #"|(?<![\d:.,])(?:[01]?\d|2[0-3])[.:h][0-5]\d\s?(?:Uhr|uur|h\b|[ap]\.?m\b\.?)"#                   // 9.41 Uhr, 9h41, 9:41 pm
    }

    /// Two years that may be a period: "2025/2026", "2024/25", "2019–2025". See `isYearRange`.
    static let yearRange = #"\#(dateStart)\#(fullYear)\s?[/\-–]\s?(?:\#(fullYear)|\d{2})\#(dateEnd)"#

    /// "2024/25" and "2019-2025" are periods; "2026-17" is more likely the number of an invoice.
    static func isYearRange(_ text: some StringProtocol) -> Bool {
        let years = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard years.count == 2 else { return false }
        return years[1] >= 100 ? years[1] > years[0] : years[1] == (years[0] + 1) % 100
    }

    /// A month by name, with the full stop of a short form: "March", "Mrz.", "sept."
    private static func monthName(_ months: String) -> String {
        #"(?i:\#(months))(?!\p{L})\.?"#
    }

    /// Text recognition confuses "1" with "l" or "I" and "0" with "O": "14.0l.2026", "2O26". Returns
    /// the text with such letters turned back into digits where they touch one. Every character keeps
    /// its place, so a position in the result is the same position in the text.
    static func digitsRestored(in text: String) -> String {
        guard text.contains(where: { "lI|Oo".contains($0) }) else { return text }
        var characters = Array(text)
        func isDigit(_ index: Int) -> Bool { characters.indices.contains(index) && characters[index].isASCII && characters[index].isNumber }
        func isEdge(_ index: Int) -> Bool { !characters.indices.contains(index) || " ./-:,".contains(characters[index]) }
        for index in characters.indices {
            let digit: Character
            switch characters[index] {
            case "l", "I", "|": digit = "1"
            case "O", "o": digit = "0"
            default: continue
            }
            // Between two digits, or with a digit on one side and the edge of the number on the other.
            if (isDigit(index - 1) && (isDigit(index + 1) || isEdge(index + 1))) || (isDigit(index + 1) && isEdge(index - 1)) {
                characters[index] = digit
            }
        }
        return String(characters)
    }

    // MARK: Amounts

    private static let amountOrDate = #"^(?:(?:[€$£]|CHF|Fr\.|EUR)\s?)?(?:"#
        + #"-?\d{1,3}(?:[.,'’   ]\d{3})*[.,]\d{1,2}"#      // 1.234,56  1,234.56  1'234.50  1 234,56
        + #"|-?\d+[.,]\d{1,2}"#                                      // 12,50
        + #"|-?\d{1,3}(?:[.'’]\d{3})*\.[-–—]{1,2}"#                  // 120.–
        + #"|\#(numericDate)"#                                       // dates
        + #")\s?(?:€|EUR|Euro|USD|GBP|CHF|Fr\.|\$|£)?$"#

    /// Amounts and dates are never redacted, even after a label that usually introduces an ID.
    static func isAmountOrDate(_ text: some StringProtocol) -> Bool {
        Regex.isMatch(amountOrDate, String(text))
    }

    private static let unit = #"(?:€|EUR|Euro|euros?|CHF|USD|GBP|Fr\.|%|kWh|kW|MWh|m²|m³|m2|m3|Smc|Std\.|hrs?\b|h\b|ct\b|U/l)"#
    /// Amounts and quantities: what a thing costs or how much of it there is.
    static let amounts = #"(?:[€$£]|CHF|EUR)\s?-?\d[\d.,'’   ]*\d"#             // CHF 1'184.70  £1,381.62
        + #"|(?<![\d.,'’])-?\d[\d.'’   ]*,\d{1,2}(?![.,]?\d)(?:\s?\#(unit))?"#  // 9.600,00 euro  12,50
        + #"|(?<![\d.,'’])-?\d[\d,'’]*\.\d{2}(?![.,]?\d)(?:\s?\#(unit))?"#      // 1,381.62  49.80
        + #"|(?<![\p{L}\d.,'’])\d[\d.,'’]*\s?\#(unit)"#                         // 21 %  2.845 kWh

    // MARK: Addresses

    /// A house number as used in German and Dutch addresses: "7a", "12-14", "263-A", and the Austrian
    /// staircase and door forms "12/3/7" and "12, Stiege 2, Top 7". Never the start of an amount.
    static let houseNumber = #"\d{1,4}(?:\s?[a-zA-Z](?!\p{L})|-[A-Za-z]{1,2}(?!\p{L}))?"#
        + #"(?:\s?[-–/]\s?\d{1,4}(?:\s?[a-zA-Z](?!\p{L}))?){0,3}(?![.,'’]?\d)(?!\p{L})"#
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
