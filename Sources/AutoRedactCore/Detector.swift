import CoreGraphics
import Foundation
import NaturalLanguage

/// Finds sensitive information in recognized text. Amounts, dates and cost items are left alone.
///
/// Detection is rule-based and currently covers German and English documents. To add a language,
/// extend the label lists and address patterns below and add its common words to `stopWords`.
public struct Detector {
    public init() {}

    private struct Hit {
        var range: Range<String.Index>
        var category: RedactionCategory
    }

    // MARK: Patterns (German and English)

    private enum Kind { case plain, idValue, birthdate, name, postcodeCity, usCity }

    private struct Rule {
        let pattern: String
        let group: Int
        let category: RedactionCategory
        let kind: Kind

        init(_ pattern: String, _ group: Int, _ category: RedactionCategory, _ kind: Kind = .plain) {
            self.pattern = pattern; self.group = group; self.category = category; self.kind = kind
        }
    }

    private static let idLabel = """
    (?:(?:Kunden|Vertrags|Vertragskonto|Zähler|Mieter|Rechnungs|Objekt|Wohnungs|Einheiten|Steuer|Personal|\
    Versicherungs|Versicherungsschein|Versicherten|Mitglieds|Akten|Buchungs|Debitoren|Kreditoren|Mandats|Geschäftspartner|\
    Ausweis|Policen?|Verbrauchsstellen|Abnahmestellen|Liegenschafts|Nutzer|Bestell|Auftrags|Beleg|Vorgangs|\
    Referenz|Sozialversicherungs|Rentenversicherungs|Verwaltungs|Abrechnungs|Geräte|Kassen|AHV|SV|Firmenbuch|Liegenschafts|Mietvertrags|Dossier)[\\s\\-]?\
    (?:nummer|nr\\.?|no\\.?|ID|kennung|zeichen)\
    |Aktenzeichen|Geschäftszahl|Aktenzahl|SVNR|VSNR|AHVN13|ZVR(?:-Zahl)?|DVR(?:-?Nr\\.?|-?Nummer)?|UID(?:-?Nr\\.?|-?Nummer)?|Az\\.|Mandatsreferenz|Gläubiger-?ID(?:entifikationsnummer)?|Steuer-?ID|IdNr\\.?|St\\.?-?Nr\\.?\
    |USt\\.?-?Id(?:Nr)?\\.?|Unser Zeichen|Ihr Zeichen|Vertragskonto|Kassenzeichen|Marktlokation|Messlokation\
    |MaLo(?:-ID)?|MeLo(?:-ID)?\
    |(?:Account|Acct\\.?|A/C|Customer|Client|Contract|Agreement|Invoice|Bill|Statement|Reference|Policy|Member(?:ship)?\
    |Meter|Tenant|Tenancy|Order|Tax|Case|Claim|Employee|Staff|Payroll|Property|Booking|Confirmation|Insurance\
    |Licen[sc]e|Passport|Registration|Serial|Tracking|Transaction|Document|File|Patient|Student|Social\\sSecurity\
    |National\\sInsurance|Driver'?s\\sLicen[sc]e|VAT|Company|Supply|Service|User|Loan|Mortgage|Receipt|Quote|Ticket\
    |Permit|ID)\\s?(?:(?:number|num|nbr|no|id|code|reference|ref|reg)\\b\\.?|\\#)\
    |(?-i:SSN|NINO|TIN|EIN|UTR|MPAN|MPRN)\\b|NI\\sNumber|Tax\\sID|Our\\sref(?:erence)?\\b\\.?|Your\\sref(?:erence)?\\b\\.?\
    |Ref\\b\\.?(?=\\s*[:\\#]))
    """
    private static let idValue = "[A-Za-z0-9][A-Za-z0-9\\-/._]*(?: \\d[A-Za-z0-9\\-/._]*)*"

    private static let nameLabel = """
    (?i:Mieter(?:in)?|Vermieter(?:in)?|Eigentümer(?:in)?|Vorname|Nachname|Kontoinhaber(?:in)?|Inhaber(?:in)?|\
    Empfänger(?:in)?|Zahlungsempfänger|Ansprechpartner(?:in)?|Sachbearbeiter(?:in)?|Bearbeiter(?:in)?|\
    Nutzer(?:in)?|Verwalter(?:in)?|Hausverwaltung|Mieterschaft|Vermieterschaft|Bewirtschafter(?:in)?|Full\\sname|First\\sname|Last\\sname|Surname|Name|Tenant|Landlord|\
    Account\\sholder|Account\\sname|Owner|Recipient|Payee|Beneficiary|Contact(?:\\sperson|\\sname)?|Customer(?:\\sname)?|\
    Client(?:\\sname)?|Attn\\.?|Attention|Policy\\s?holder|Insured|Patient|Employee|Bill(?:ed)?\\sto|Ship(?:ped)?\\sto|\
    Sold\\sto|Prepared\\sfor|Prepared\\sby|Issued\\sto|Signed(?:\\sby)?|Authori[sz]ed\\sby|Occupier|Resident|Lessee|Lessor)
    """
    private static let nameWord = "[A-ZÄÖÜ][\\wäöüß'’\\-]+"

    private static let streetSuffix = "(?i:straße|strasse|str\\.|weg|platz|allee|gasse|gässli|ring|damm|ufer|chaussee|steig|pfad|gürtel|zeile|kai|promenade|halde)"
    /// House number, optionally with a range or the Austrian staircase/door form ("12/3/7", "Stiege 2, Top 7").
    private static let houseNumber = "\\d{1,4}\\s?[a-zA-Z]?(?:\\s?[-–/]\\s?\\d{1,4}\\s?[a-zA-Z]?){0,3}(?![.,'’]?\\d)(?![a-zA-Z])(?:,?\\s(?:Stiege|Stg\\.|Top|Tür|Türe)\\s?\\d{1,3}[a-zA-Z]?)*"
    /// Four-digit postcode and town (Austria, Switzerland, Liechtenstein). Only accepted in an address context.
    private static let shortPostcode = "(?<![\\d.,'’/])(?:(?:A|AT|CH|FL|LI)-\\s?)?\\d{4}\\s+(?:(?:Bad|Sankt|St\\.|Neu|Alt|Groß|Gross|Klein|Ober|Unter|La|Le|Les)\\s)?[A-ZÄÖÜÉÈ][a-zäöüßéèêâôûàç]+(?:-[A-ZÄÖÜÉÈ]?[a-zäöüßéèêâôûàç]+)*(?:\\s(?:am|an der|im|bei|ob der|vor der|in der)\\s[A-ZÄÖÜ][a-zäöüß]+)?"
    private static let englishStreet = """
    (?i:Street|St|Road|Rd|Avenue|Ave|Lane|Ln|Drive|Dr|Boulevard|Blvd|Court|Ct|Place|Pl|Square|Sq|Terrace|Way|Close|\
    Crescent|Cres|Gardens|Grove|Parkway|Pkwy|Highway|Hwy|Circle|Cir|Trail|Mews)
    """
    private static let usState = """
    (?:AL|AK|AZ|AR|CA|CO|CT|DE|DC|FL|GA|HI|ID|IL|IN|IA|KS|KY|LA|ME|MD|MA|MI|MN|MS|MO|MT|NE|NV|NH|NJ|NM|NY|NC|ND|OH|OK|OR|PA|\
    RI|SC|SD|TN|TX|UT|VT|VA|WA|WV|WI|WY)
    """
    private static let birthDate = """
    (\\d{1,2}[./\\-]\\s?\\d{1,2}[./\\-]\\s?\\d{2,4}|\\d{1,2}(?:st|nd|rd|th)?\\.?\\s[A-Za-zä]+\\s\\d{4}|[A-Z][a-z]+\\s\\d{1,2},?\\s\\d{4})
    """

    /// Patterns are case-sensitive unless they say otherwise.
    private static let rules: [Rule] = [
        // Bank
        Rule("\\b[A-Z]{2}\\d{2}(?:\\s?[A-Z0-9]{4}){2,7}(?:\\s?\\d{1,3})?(?![A-Za-z0-9])", 0, .bank),
        Rule("(?i)\\b(?:BIC|SWIFT)(?:-Code)?\\s*:?\\s*([A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?)\\b", 1, .bank),
        Rule("(?i)\\b(?:Konto(?:nummer|-?Nr\\.?)?|Kto\\.?(?:-?Nr\\.?)?|BLZ|Bankleitzahl)\\s*:?\\s*(\\d[\\d ]{3,}\\d)", 1, .bank),
        Rule("(?i)\\bsort\\s?code\\s*:?\\s*(\\d{2}[- ]?\\d{2}[- ]?\\d{2})(?!\\d)", 1, .bank),
        Rule("(?i)\\b(?:routing|ABA)(?:\\s(?:transit\\s)?(?:number|no\\.?|\\#))?\\s*:?\\s*(\\d{9})(?!\\d)", 1, .bank),
        Rule("(?<![\\d.,])(?:\\d{4}[ \\-]){3}\\d{4}(?![\\d.,]\\d)", 0, .bank), // card numbers
        // Contact
        Rule("[A-Za-z0-9._%+\\-]+\\s?@\\s?[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}", 0, .contact),
        Rule("(?i)\\b(?:Mobiltelefon|Telefon|Telefax|Telephone|Tel|Fax|Mobile|Mobil|Handy|Natel|Festnetz|Direktwahl|Fon|Phone|Cell|Ph)\\b\\.?\\s*:?\\s*(\\+?\\(?\\d[\\d /().\\-]{5,}\\d)", 1, .contact),
        Rule("(?<![\\d.,])(?:\\+\\d{1,3}|0049)[\\d /().\\-]{6,}\\d", 0, .contact),
        Rule("(?<![\\d.,])0\\d{2,5}\\s?[/\\-]\\s?\\d[\\d \\-]{3,}\\d", 0, .contact),
        Rule("(?<![\\d.,£$€])0\\d{2,4}[ ]\\d{3,4}[ ]?\\d{3,4}(?![\\d.,]\\d)", 0, .contact),
        Rule("(?<![\\d.,'’/])0\\d{2}[ ]\\d{3}[ ]\\d{2}[ ]\\d{2}(?![\\d.,])", 0, .contact), // Swiss: 044 123 45 67
        Rule("(?<![\\d.,'’/])01[ ]\\d{3}[ ]?\\d{2}[ ]?\\d{2,3}(?![\\d.,])", 0, .contact), // Vienna: 01 234 56 78
        Rule("\\(\\d{3}\\)\\s?\\d{3}[ .\\-]\\d{4}(?!\\d)", 0, .contact),
        Rule("(?<![\\d.,\\-])\\d{3}[.\\-]\\d{3}[.\\-]\\d{4}(?![\\d\\-])", 0, .contact),
        // IDs
        Rule("(?i)\\b(?:geb\\.|geboren(?: am)?|Geburtsdatum|date of birth|D\\.?O\\.?B\\.?|born(?: on)?|birth ?date)\\s*:?\\s*\(birthDate)", 1, .id, .birthdate),
        Rule("(?<![\\d\\-])\\d{3}-\\d{2}-\\d{4}(?![\\d\\-])", 0, .id), // US social security number
        Rule("\\b[A-CEGHJ-PR-TW-Z]{2}\\s?\\d{2}\\s?\\d{2}\\s?\\d{2}\\s?[A-D]\\b", 0, .id), // UK national insurance number
        Rule("(?<![\\d.])756\\.\\d{4}\\.\\d{4}\\.\\d{2}(?!\\d)", 0, .id), // Swiss AHV number
        Rule("\\bATU\\s?\\d{8}\\b", 0, .id), // Austrian VAT number
        Rule("\\bCHE-?\\d{3}\\.\\d{3}\\.\\d{3}(?:\\s?(?:MWST|TVA|IVA))?", 0, .id), // Swiss company number
        Rule("(?i)\\b\(idLabel)\\s*[:.]?\\s*\\#?\\s*(\(idValue))", 1, .id, .idValue),
        // Names
        Rule("\\b(?:Herrn|Herr|Frau|Familie|Fam\\.|Eheleute)\\s+((?:(?:Dr\\.|Prof\\.|med\\.|und|u\\.)\\s+)*\(nameWord)(?:\\s+(?:und\\s+|u\\.\\s+)?\(nameWord)){0,2})", 1, .name, .name),
        Rule("\\b(?:Mr|Mrs|Ms|Miss|Mx|Messrs)\\b\\.?\\s+(\(nameWord)(?:\\s+(?:and\\s+|&\\s+)?\(nameWord)){0,2})", 1, .name, .name),
        Rule("\\b(?:Dr\\.|Prof\\.)\\s+((?:(?:med\\.|jur\\.|Dr\\.)\\s+)*\(nameWord)(?:\\s+\(nameWord))?)", 1, .name, .name),
        Rule("\\bDear\\s+(\(nameWord)(?:\\s\(nameWord)){0,2})\\s?[,:]", 1, .name, .name),
        Rule("\\b\(nameLabel)\\s*:\\s*((?:(?:Herrn?|Frau|Dr\\.|Prof\\.|Mr\\.?|Mrs\\.?|Ms\\.?|Miss)\\s+)*\(nameWord)\\.?(?:\\s+(?:und\\s+|u\\.\\s+|and\\s+|&\\s+|von\\s+|van\\s+|de\\s+)?\(nameWord)\\.?){0,3})", 1, .name, .name),
        // Addresses, German
        Rule("\\b[A-ZÄÖÜ][\\wäöüß\\-.]*\(streetSuffix)\\s+\(houseNumber)", 0, .address),
        Rule("\\b(?:[A-ZÄÖÜ][\\wäöüß\\-.]*\\s){1,2}(?:Straße|Strasse|Str\\.|Weg|Platz|Allee|Gasse|Ring|Damm|Ufer|Chaussee|Gürtel|Zeile|Kai|Promenade)\\s+\(houseNumber)", 0, .address),
        Rule("\\b(?:Am|An der|An den|Im|In der|In den|Zum|Zur|Auf dem|Auf der|Unter den|Hinter dem|Hinter der)\\s[A-ZÄÖÜ][\\wäöüß\\-]+\\s+\(houseNumber)", 0, .address),
        Rule("\\b(?:D-)?\\d{5}\\s+((?:(?:Bad|Sankt|St\\.|Neu|Alt|Groß|Klein|Hohen|Ober|Unter)\\s)?[A-ZÄÖÜ][a-zäöüß]+(?:-[A-ZÄÖÜ][a-zäöüß]+)*(?:\\s(?:am|an der|im|bei|ob der|vor der|in der)\\s[A-ZÄÖÜ][a-zäöüß]+)?)", 0, .address, .postcodeCity),
        // Addresses, English
        Rule("(?<![\\d.,£$€])(?:(?i:Flat|Apt|Apartment|Unit|Suite)\\.?\\s\\w+,?\\s+)?\\d{1,5}[A-Za-z]?(?:[-/]\\d{1,4})?,?\\s+(?:[A-Z][\\w'’.\\-]*\\s+){1,4}?\(englishStreet)\\b\\.?(?:,?\\s+(?i:Apt|Apartment|Suite|Ste|Unit|Flat)\\.?\\s?\\#?\\s?\\w+|,?\\s+\\#\\s?\\w+)?", 0, .address),
        Rule("(?i)\\bP\\.?\\s?O\\.?\\s?Box\\s+\\d+", 0, .address),
        Rule("(?:\\b[A-Z][a-z]+(?:[\\s\\-][A-Z][a-z]+)?,?\\s+)?\\b[A-Z]{1,2}\\d[A-Z\\d]?\\s?\\d[A-Z]{2}\\b", 0, .address), // UK postcode
        Rule("\\b(?:[A-Z][a-zA-Z.\\-]+\\s){0,2}[A-Z][a-zA-Z.\\-]+,?\\s+\(usState)\\s+\\d{5}(?:-\\d{4})?(?!\\d)", 0, .address, .usCity), // City, ST 12345
    ]

    private static let stopWords: Set<String> = [
        "Ihre", "Ihr", "Ihren", "Ihrer", "Ihnen", "Sie", "Wir", "Die", "Der", "Das", "Den", "Dem", "Und", "Für", "Mit", "Von",
        "Abrechnung", "Nebenkosten", "Nebenkostenabrechnung", "Betriebskosten", "Betriebskostenabrechnung", "Heizkosten",
        "Heizung", "Wasser", "Abwasser", "Strom", "Gas", "Müll", "Müllabfuhr", "Grundsteuer", "Versicherung", "Hausmeister",
        "Summe", "Gesamt", "Gesamtkosten", "Betrag", "Kosten", "Kostenart", "Anteil", "Vorauszahlung", "Vorauszahlungen",
        "Nachzahlung", "Guthaben", "Zeitraum", "Abrechnungszeitraum", "Datum", "Seite", "Euro", "EUR", "Mieter", "Mieterin",
        "Vermieter", "Wohnung", "Objekt", "Rechnung", "Telefon", "Bank", "IBAN", "BIC", "Liter", "Einheiten", "Stück",
        "Tage", "Personen", "Wohnfläche", "Verbrauch", "Umlage", "Umlageschlüssel", "Gartenpflege", "Aufzug", "Reinigung",
        "Straßenreinigung", "Schornsteinfeger", "Allgemeinstrom", "Winterdienst", "Kabel", "Sehr", "Geehrte", "Geehrter",
        "Damen", "Herren", "Grüße", "Grüßen", "Freundlichen", "Hausverwaltung", "Verwaltung", "GmbH", "Dr.", "Prof.",
        "Herr", "Herrn", "Frau", "Familie", "Eheleute", "Betreff", "Januar", "Februar", "März", "April", "Mai", "Juni",
        "Juli", "August", "September", "Oktober", "November", "Dezember", "Jahr", "Monat", "Monate", "Uhr", "Kwh", "Ergebnis",
        // Austria and Switzerland
        "Jänner", "Feber", "Liegenschaft", "Akonto", "Akontozahlung", "Akontozahlungen", "Saldo", "Heizkostenabrechnung",
        "Jahresabrechnung", "Hauswart", "Hauswartung", "Hausbesorger", "Kehricht", "Warmwasser", "Kaltwasser", "Mietzins",
        "Miete", "CHF", "Franken", "Rappen", "Stiege", "Top", "Tür", "Rauchfangkehrer", "Kanal", "Kanalgebühr", "Müllgebühr",
        "Verwaltungshonorar", "Rücklage", "Reparaturrücklage", "Total", "Zwischentotal", "Mieterschaft", "Vermieterschaft",
        "Bewirtschaftung", "Schlussabrechnung", "Nachforderung", "Gutschrift", "Immo", "Verwaltungen",
        // English
        "Dear", "Sir", "Madam", "Miss", "Customer", "Customers", "Tenant", "Tenants", "Landlord", "Resident", "Occupier",
        "Valued", "Member", "Client", "Homeowner", "Invoice", "Statement", "Total", "Subtotal", "Amount", "Balance", "Due",
        "Date", "Page", "Account", "Payment", "Payments", "Rent", "Service", "Services", "Charge", "Charges", "Water",
        "Electricity", "Energy", "Heating", "Council", "Tax", "Bill", "Billing", "Summary", "Period", "Description", "VAT",
        "Thank", "Thanks", "You", "Your", "Yours", "The", "And", "For", "With", "From", "Please", "Regards", "Sincerely",
        "Faithfully", "Kind", "Best", "January", "February", "March", "May", "June", "July", "October", "December",
        "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "Ltd", "Limited", "Inc", "LLC", "Corp",
        "Company", "Units", "Unit", "Litres", "Liters", "Gallons", "Days", "Months", "Years", "People", "Items", "Hours",
        "Insurance", "Maintenance", "Management", "Cleaning", "Garden", "Deposit", "Credit", "Debit", "Refund", "Fee", "Fees",
        "Usage", "Reading", "Previous", "Current", "Cost", "Costs", "Share", "Phone", "Email", "Notice", "Subject", "Re",
        "Mr", "Mrs", "Ms", "Mx", "Mr.", "Mrs.", "Ms.", "Team", "Department", "Office", "Support", "USD", "GBP",
        "Property", "Properties", "Estate", "Estates", "Housing", "Group", "Holdings", "Partners", "Associates", "Lettings",
        "Homes", "Realty", "Partner", "Immobilien", "Wohnungsbau", "Gesellschaft", "Genossenschaft", "Stadtwerke",
    ]

    private static var regexCache: [String: NSRegularExpression] = [:]
    private static let cacheLock = NSLock()

    private static func regex(_ pattern: String) -> NSRegularExpression {
        cacheLock.lock(); defer { cacheLock.unlock() }
        if let r = regexCache[pattern] { return r }
        let r = try! NSRegularExpression(pattern: pattern)
        regexCache[pattern] = r
        return r
    }

    private static func matches(_ pattern: String, in text: String, group: Int = 0) -> [Range<String.Index>] {
        regex(pattern).matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range(at: group), in: text)
        }
    }

    private static func isMatch(_ pattern: String, _ text: String) -> Bool {
        regex(pattern).firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func isAmountOrDate(_ s: String) -> Bool {
        // Also Swiss notation: 1'234.50, CHF 12.50, 120.–
        isMatch("^(?:(?:[€$£]|CHF|Fr\\.|EUR)\\s?)?(?:-?\\d{1,3}(?:[.,'’]\\d{3})*[.,]\\d{1,2}|-?\\d+[.,]\\d{1,2}|-?\\d{1,3}(?:[.'’]\\d{3})*\\.[-–—]{1,2}|\\d{1,2}[./]\\d{1,2}[./]\\d{2,4}|\\d{4}-\\d{2}-\\d{2})\\s?(?:€|EUR|Euro|USD|GBP|CHF|Fr\\.|\\$|£)?$", s)
    }

    // MARK: Detection

    public func detect(pages: [[TextLine]]) -> [Finding] {
        analyze(pages: pages).findings
    }

    /// Returns the findings and, per page, the recognized text with every finding replaced by a
    /// placeholder such as `[NAME]`. The text is safe to hand to tools that must not see the original.
    public func analyze(pages: [[TextLine]]) -> (findings: [Finding], redactedText: [String]) {
        var hits: [[[Hit]]] = pages.map { $0.map { _ in [] } }

        func add(_ page: Int, _ line: Int, _ range: Range<String.Index>, _ category: RedactionCategory) {
            let text = pages[page][line].text
            var range = range
            // Trim whitespace and trailing punctuation.
            while range.lowerBound < range.upperBound, text[range.lowerBound].isWhitespace {
                range = text.index(after: range.lowerBound)..<range.upperBound
            }
            while range.lowerBound < range.upperBound {
                let last = text[text.index(before: range.upperBound)]
                guard last.isWhitespace || ",;:".contains(last) else { break }
                range = range.lowerBound..<text.index(before: range.upperBound)
            }
            guard !range.isEmpty else { return }
            let existing = hits[page][line]
            if existing.contains(where: { $0.range.lowerBound <= range.lowerBound && $0.range.upperBound >= range.upperBound }) { return }
            hits[page][line].removeAll { range.lowerBound <= $0.range.lowerBound && range.upperBound >= $0.range.upperBound }
            hits[page][line].append(Hit(range: range, category: category))
        }

        for (p, lines) in pages.enumerated() {
            let language = Self.language(of: lines)
            for (l, line) in lines.enumerated() {
                let text = line.text

                for rule in Self.rules {
                    for range in Self.matches(rule.pattern, in: text, group: rule.group) {
                        var range = range
                        let value = String(text[range])
                        switch rule.kind {
                        case .idValue:
                            guard value.contains(where: \.isNumber), !Self.isAmountOrDate(value) else { continue }
                        case .name:
                            // Drop trailing ordinary words ("Frau Müller Ihre Abrechnung").
                            var words = text[range].split(separator: " ") // substrings share the line's indices
                            while let last = words.last, Self.stopWords.contains(String(last)) || ["&", "und", "and", "u."].contains(last) { words.removeLast() }
                            guard let last = words.last, !words.allSatisfy({ Self.stopWords.contains(String($0)) }) else { continue }
                            range = range.lowerBound..<last.endIndex
                        case .postcodeCity:
                            // Skip "12345 Liter" and similar.
                            let city = value.split(separator: " ").dropFirst().first.map(String.init) ?? ""
                            if Self.stopWords.contains(city) { continue }
                        case .usCity:
                            // "Tenant ID 55731" is a labelled number, not a city in Idaho.
                            if Self.isMatch("(?i)\\b\(Self.idLabel)", value) { continue }
                        case .plain, .birthdate:
                            break
                        }
                        add(p, l, range, rule.category)
                    }
                }

                // Label without a value on the same line: look right, then below (table layouts).
                if let labelRange = Self.matches("(?i)^\\W*\(Self.idLabel)\\s*[:.\\#]?\\s*$", in: text).first, !labelRange.isEmpty,
                   let n = nearest(.right, to: l, in: lines) ?? nearest(.below, to: l, in: lines) {
                    let other = lines[n].text
                    if let valueRange = Self.matches("^\\s*:?\\s*\\#?\\s*(\(Self.idValue))", in: other, group: 1).first {
                        let value = String(other[valueRange])
                        if value.contains(where: \.isNumber), !Self.isAmountOrDate(value) { add(p, n, valueRange, .id) }
                    }
                }

                // An IBAN that OCR split into two pieces on the same row ("... IBAN CH93" | "0076 2011 6238 5295 7").
                if let head = Self.matches("\\b[A-Z]{2}\\d{2}(?:\\s?[A-Z0-9]{4}){0,6}\\s*$", in: text).first,
                   let n = nearest(.right, to: l, in: lines),
                   let tail = Self.matches("^\\s*[A-Z0-9]{4}(?:\\s?[A-Z0-9]{4})*(?:\\s?[A-Z0-9]{1,3})?(?![A-Za-z0-9])", in: lines[n].text).first {
                    let length = (text[head] + lines[n].text[tail]).filter { $0.isLetter || $0.isNumber }.count
                    if (15...34).contains(length) {
                        add(p, l, head, .bank)
                        add(p, n, tail, .bank)
                    }
                }

                // Address blocks: a name on its own line, below a lone salutation or above a street address.
                let addressLength = hits[p][l].filter { $0.category == .address }
                    .reduce(0) { $0 + text.distance(from: $1.range.lowerBound, to: $1.range.upperBound) }
                var nameLine: Int?
                if Self.isMatch("^\\s*(?:Herrn?|Frau|Familie|Eheleute|Mr\\.?|Mrs\\.?|Ms\\.?|Miss|Mx\\.?)\\s*$", text) {
                    nameLine = nearest(.below, to: l, in: lines)
                } else if addressLength * 10 >= text.count * 6 {
                    nameLine = nearest(.above, to: l, in: lines)
                }
                if let n = nameLine, let range = Self.matches("^\\s*(\(Self.nameWord)(?:\\s+\(Self.nameWord)){1,3})\\s*$", in: lines[n].text, group: 1).first,
                   !lines[n].text[range].split(separator: " ").contains(where: { Self.stopWords.contains(String($0)) }) {
                    add(p, n, range, .name)
                }

                // Person names found by the on-device language model.
                let tagger = NLTagger(tagSchemes: [.nameType])
                tagger.string = text
                tagger.setLanguage(language, range: text.startIndex..<text.endIndex)
                tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                                     options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
                    guard tag == .personalName else { return true }
                    let value = String(text[range])
                    let words = value.split(separator: " ").map(String.init)
                    if value.count >= 3, value.first?.isUppercase == true, !value.contains(where: \.isNumber),
                       !words.contains(where: { Self.stopWords.contains($0) }) {
                        add(p, l, range, .name)
                    }
                    return true
                }
            }
        }

        // Four-digit postcodes (Austria, Switzerland, Liechtenstein) look like years or amounts,
        // so they only count next to a street, below a street line, with a country prefix, or alone on a line.
        func addressShare(_ p: Int, _ l: Int) -> Double {
            let text = pages[p][l].text
            let covered = hits[p][l].filter { $0.category == .address }
                .reduce(0) { $0 + text.distance(from: $1.range.lowerBound, to: $1.range.upperBound) }
            return text.isEmpty ? 0 : Double(covered) / Double(text.count)
        }
        for (p, lines) in pages.enumerated() {
            for (l, line) in lines.enumerated() {
                let text = line.text
                for range in Self.matches(Self.shortPostcode, in: text) {
                    let value = text[range]
                    let number = Int(value.drop(while: { !$0.isNumber }).prefix(4)) ?? 0
                    let town = value.split(separator: " ").dropFirst().first.map(String.init) ?? ""
                    if Self.stopWords.contains(town) { continue }
                    let hasCountryPrefix = value.first?.isLetter == true
                    let followsStreet = hits[p][l].contains {
                        $0.category == .address && $0.range.upperBound <= range.lowerBound
                            && text.distance(from: $0.range.upperBound, to: range.lowerBound) <= 3
                    }
                    let belowStreet = nearest(.above, to: l, in: lines).map { addressShare(p, $0) >= 0.6 } ?? false
                    let aloneOnLine = text.trimmingCharacters(in: .whitespaces).count <= value.count + 1
                    if hasCountryPrefix || followsStreet || belowStreet || (aloneOnLine && !(1900...2099).contains(number)) {
                        add(p, l, range, .address)
                    }
                }
            }
        }

        // A name found once is redacted everywhere (e.g. the surname alone in the letter text).
        var nameTokens = Set<String>()
        for (p, lines) in pages.enumerated() {
            for (l, line) in lines.enumerated() {
                for hit in hits[p][l] where hit.category == .name {
                    for word in line.text[hit.range].split(whereSeparator: { !$0.isLetter && $0 != "-" }) {
                        let token = String(word)
                        if token.count >= 4, token.first?.isUppercase == true, !Self.stopWords.contains(token) {
                            nameTokens.insert(token)
                        }
                    }
                }
            }
        }
        if !nameTokens.isEmpty {
            let alternation = nameTokens.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
            let pattern = "(?<![\\wäöüßÄÖÜ])(?:\(alternation))(?![\\wäöüßÄÖÜ])"
            for (p, lines) in pages.enumerated() {
                for (l, line) in lines.enumerated() {
                    for range in Self.matches(pattern, in: line.text) { add(p, l, range, .name) }
                }
            }
        }

        var findings: [Finding] = []
        var redactedText: [String] = []
        for (p, lines) in pages.enumerated() {
            var pageText: [String] = []
            for (l, line) in lines.enumerated() {
                var redacted = ""
                var cursor = line.text.startIndex
                for hit in hits[p][l].sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
                    let box = line.box(for: hit.range)
                    let pad = box.height * 0.12
                    findings.append(Finding(pageIndex: p, rect: box.insetBy(dx: -pad, dy: -pad),
                                            category: hit.category, text: String(line.text[hit.range])))
                    guard hit.range.upperBound > cursor else { continue }
                    if hit.range.lowerBound > cursor { redacted += line.text[cursor..<hit.range.lowerBound] }
                    redacted += "[\(hit.category.rawValue.uppercased())]"
                    cursor = hit.range.upperBound
                }
                redacted += line.text[cursor...]
                pageText.append(redacted)
            }
            let rows = Self.rows(of: lines).map { row in row.map { pageText[$0] }.joined(separator: "\t") }
            redactedText.append(rows.joined(separator: "\n"))
        }
        return (findings, redactedText)
    }

    /// Groups the lines of a page into visual rows (top to bottom, cells left to right), so that table
    /// rows such as "Water   3,912.40   489.05" stay together even though OCR reads them column by column.
    private static func rows(of lines: [TextLine]) -> [[Int]] {
        var rows: [[Int]] = []
        for index in lines.indices.sorted(by: { lines[$0].rect.minX < lines[$1].rect.minX }) {
            let rect = lines[index].rect
            var best: (row: Int, distance: CGFloat)?
            for (r, row) in rows.enumerated() {
                // Compare with the nearest cell to the left, which tolerates slightly skewed scans.
                let last = lines[row[row.count - 1]].rect
                let distance = abs(last.midY - rect.midY)
                if last.maxX <= rect.minX + 0.01, distance < 0.7 * max(last.height, rect.height),
                   distance < (best?.distance ?? .infinity) {
                    best = (r, distance)
                }
            }
            if let best { rows[best.row].append(index) } else { rows.append([index]) }
        }
        return rows.sorted { lines[$0[0]].rect.midY < lines[$1[0]].rect.midY }
    }

    /// German or English, whichever dominates the page. Used for the name model.
    private static func language(of lines: [TextLine]) -> NLLanguage {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.german, .english]
        recognizer.processString(lines.map(\.text).joined(separator: "\n"))
        return recognizer.dominantLanguage ?? .german
    }

    private enum Direction { case right, below, above }

    /// The closest line in the given direction: in the same row to the right, or directly below or above.
    private func nearest(_ direction: Direction, to index: Int, in lines: [TextLine]) -> Int? {
        let origin = lines[index].rect
        var best: (Int, CGFloat)?
        for (i, other) in lines.enumerated() where i != index {
            let r = other.rect
            let gap: CGFloat
            switch direction {
            case .right:
                guard abs(r.midY - origin.midY) < origin.height * 0.6, r.minX >= origin.maxX - 0.005 else { continue }
                gap = r.minX - origin.maxX
                guard gap < 0.35 else { continue }
            case .below, .above:
                guard min(r.maxX, origin.maxX) - max(r.minX, origin.minX) > 0 else { continue }
                gap = direction == .below ? r.minY - origin.maxY : origin.minY - r.maxY
                guard gap > -origin.height * 0.3, gap < origin.height * 2.5 else { continue }
            }
            if gap < (best?.1 ?? .infinity) { best = (i, gap) }
        }
        return best?.0
    }
}
