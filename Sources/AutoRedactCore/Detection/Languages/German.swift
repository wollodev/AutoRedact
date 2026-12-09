extension Vocabulary {
    /// German as used in Germany, Austria and Switzerland.
    static let german = Vocabulary(
        language: .german,
        ocrLanguage: "de-DE",
        numberLabels: [
            // "Kundennummer", "Vertrags-Nr.", "Steuer-ID", "Aktenzeichen"
            Regex.anyOf(germanNumberSubjects) + #"[\s\-]?(?:nummer|nr\.?|no\.?|ID|kennung|zeichen)"#,
            "Aktenzeichen", "Geschäftszahl", "Aktenzahl", #"Az\."#, "Mandatsreferenz", "Kassenzeichen",
            "Unser Zeichen", "Ihr Zeichen", "Vertragskonto", "Kundenkonto", #"Referenz(?=\s*:)"#, "Zahlungsreferenz",
            // Any other compound ending in "nummer" (also Dutch), except those that are not personal or are phone numbers
            #"(?!(?:Seiten|Haus|Zimmer|Positions|Artikel|Telefon|Fax|Ruf|Mobil|Handy|Telefoon)nummer)\p{L}{3,}nummer"#,
            #"Gläubiger-?ID(?:entifikationsnummer)?"#, #"Steuer-?ID"#, #"IdNr\.?"#, #"St\.?-?Nr\.?"#, #"USt\.?-?Id(?:Nr)?\.?"#,
            "Marktlokation", "Messlokation", #"MaLo(?:-ID)?"#, #"MeLo(?:-ID)?"#,
            // Austria and Switzerland
            "SVNR", "VSNR", "AHVN13", #"ZVR(?:-Zahl)?"#, #"DVR(?:-?Nr\.?|-?Nummer)?"#, #"UID(?:-?Nr\.?|-?Nummer)?"#,
        ],
        nameLabels: [
            #"Mieter(?:in)?"#, #"Vermieter(?:in)?"#, #"Eigentümer(?:in)?"#, "Vorname", "Nachname", "Name",
            #"Kontoinhaber(?:in)?"#, #"Inhaber(?:in)?"#, #"Empfänger(?:in)?"#, "Zahlungsempfänger",
            #"Ansprechpartner(?:in)?"#, #"Sachbearbeiter(?:in)?"#, #"Bearbeiter(?:in)?"#, #"Nutzer(?:in)?"#,
            #"Verwalter(?:in)?"#, #"Arbeitnehmer(?:in)?"#, #"Dienstnehmer(?:in)?"#, #"Mitarbeiter(?:in)?"#, #"Patient(?:in)?"#,
            #"Versicherte(?:r)?"#, #"Versicherungsnehmer(?:in)?"#, "Hausverwaltung", "Mieterschaft", "Vermieterschaft", #"Bewirtschafter(?:in)?"#,
        ],
        phoneLabels: ["Telefonnummer", "Mobilnummer", "Handynummer", "Faxnummer", "Rufnummer", "Mobiltelefon", "Telefon",
                      "Telefax", "Mobil", "Handy", "Natel", "Festnetz", "Direktwahl", "Fon"],
        birthLabels: [#"geb\."#, #"geboren(?:\sam)?"#, "Geburtsdatum"],
        // "Kontonummer", "Konto-Nr.", "Kto.", "BLZ", "Bankleitzahl (BLZ)", and the Swiss "Clearing-Nr."
        bankLabels: [#"Konto(?:nummer|-?\s?Nr\b\.?|nr\b\.?)?"#, #"Kto\b\.?(?:-?\s?Nr\b\.?)?"#, #"Bankleitzahl(?:\s?\(BLZ\))?"#, #"BLZ\b\.?"#,
                     #"Bank-?code"#, #"Clearing(?:nummer|-?\s?Nr\b\.?)?"#, #"BC-?\s?Nr\b\.?"#],
        months: ["Januar", "Jänner", "Februar", "Feber", "März", "Maerz", "April", "Mai", "Juni", "Juli", "August", "September",
                 "Oktober", "November", "Dezember", "Jan", "Feb", "Mrz", "Mär", "Apr", "Jun", "Jul", "Aug", "Sep", "Sept", "Okt", "Nov", "Dez"],
        titles: ["Herrn", "Herr", "Frau", "Familie", #"Fam\."#, "Eheleute"],
        greetings: ["Hallo", "Liebe", "Lieber", "Guten Tag"],
        nameConnectors: ["und", "u."],
        signatureWords: [#"Unterschrift\p{L}*"#, "unterschrieben", #"Unterzeichn\p{L}*"#, "gezeichnet", #"gez\."#],
        closings: [#"(?:freundliche[nmr]?|beste[nm]?|herzliche[nm]?|viele|liebe)\s+Gr(?:ü|ue)(?:ß|ss)(?:en|e)?"#, "Hochachtungsvoll", "MfG",
                   #"Freundlich\s+gr(?:ü|ue)(?:ß|ss)t"#],
        rules: [
            // Bank account and sort code before IBAN: "Konto 1234567", "BLZ 370 400 44"
            PatternRule(.bank, #"(?i)\b(?:Konto(?:nummer|-?Nr\.?)?|Kto\.?(?:-?Nr\.?)?|BLZ|Bankleitzahl)\s*:?\s*(\d[\d ]{3,}\d)"#, group: 1),
            // Phone: 0221 / 123 45 67, 0221-1234567
            PatternRule(.contact, #"(?<![\d.,])0\d{2,5}\s?[/\-]\s?\d[\d \-]{3,}\d"#),
            // Swiss phone: 044 123 45 67
            PatternRule(.contact, #"(?<![\d.,'’/])0\d{2}[ ]\d{3}[ ]\d{2}[ ]\d{2}(?![\d.,])"#),
            // Vienna phone: 01 234 56 78
            PatternRule(.contact, #"(?<![\d.,'’/])01[ ]\d{3}[ ]?\d{2}[ ]?\d{2,3}(?![\d.,])"#),
            // Swiss AHV number: 756.1234.5678.97
            PatternRule(.id, #"(?<![\d.])756\.\d{4}\.\d{4}\.\d{2}(?!\d)"#),
            // Austrian VAT number: ATU12345678
            PatternRule(.id, #"\bATU\s?\d{8}\b"#),
            // Swiss company number: CHE-123.456.789 MWST
            PatternRule(.id, #"\bCHE-?\d{3}\.\d{3}\.\d{3}(?:\s?(?:MWST|TVA|IVA))?"#),
            // Street as one word: "Rosenweg 7a", "Bahnhofstrasse 12", "Franz-Josefs-Kai 27", also "Musterweg1"
            PatternRule(.address, #"\b\#(germanStreetPrefix)?[A-ZÄÖÜ][\wäöüß\-.]*\#(germanStreetSuffix)\s*\#(Patterns.houseNumber)"#),
            // Street as separate words: "Mariahilfer Straße 12/3/7", "Alter Markt Platz 3"
            PatternRule(.address, #"\b(?:[A-ZÄÖÜ][\wäöüß\-.]*\s){1,2}(?:Straße|Strasse|Str\.|Weg|Platz|Allee|Gasse|Ring|Damm|Ufer|Chaussee|Gürtel|Zeile|Kai|Promenade)\s+\#(Patterns.houseNumber)"#),
            // Street with a preposition: "Am Hang 3", "An der Alster 12"
            PatternRule(.address, #"\b(?:Am|An der|An den|Im|In der|In den|Zum|Zur|Auf dem|Auf der|Unter den|Hinter dem|Hinter der)\s[A-ZÄÖÜ][\wäöüß\-]+\s+\#(Patterns.houseNumber)"#,
                        isValid: RuleCheck.isStreetAfterPreposition),
        ],
        stopWords: [
            "Kollege", "Kollegin", "Kollegen", "Vorname", "Nachname", "Name", "Ihre", "Ihr", "Ihren", "Ihrer", "Ihnen", "Sie", "Wir", "Die", "Der", "Das", "Den", "Dem", "Und", "Für", "Mit", "Von",
            "Abrechnung", "Nebenkosten", "Nebenkostenabrechnung", "Betriebskosten", "Betriebskostenabrechnung", "Heizkosten",
            "Heizung", "Wasser", "Abwasser", "Strom", "Gas", "Müll", "Müllabfuhr", "Grundsteuer", "Versicherung", "Hausmeister",
            "Summe", "Gesamt", "Gesamtkosten", "Betrag", "Kosten", "Kostenart", "Anteil", "Vorauszahlung", "Vorauszahlungen",
            "Nachzahlung", "Guthaben", "Zeitraum", "Abrechnungszeitraum", "Datum", "Seite", "Mieter", "Mieterin", "Mieterinnen",
            "Vermieter", "Wohnung", "Objekt", "Rechnung", "Telefon", "Bank", "Liter", "Einheiten", "Stück",
            "Tage", "Personen", "Wohnfläche", "Verbrauch", "Umlage", "Umlageschlüssel", "Gartenpflege", "Aufzug", "Reinigung",
            "Straßenreinigung", "Schornsteinfeger", "Allgemeinstrom", "Winterdienst", "Kabel", "Sehr", "Geehrte", "Geehrter",
            "Damen", "Herren", "Grüße", "Grüßen", "Freundlichen", "Hausverwaltung", "Verwaltung", "GmbH",
            "Herr", "Herrn", "Frau", "Familie", "Eheleute", "Betreff", "Januar", "Februar", "März", "April", "Mai", "Juni",
            "Juli", "August", "September", "Oktober", "November", "Dezember", "Jahr", "Monat", "Monate", "Uhr", "Kwh", "Ergebnis",
            "Kunde", "Kundin", "Kunden", "Bewohner", "Eigentümer", "Nachbarn", "Mitglieder", "Hallo", "Liebe", "Lieber",
            "Partner", "Immobilien", "Wohnungsbau", "Gesellschaft", "Genossenschaft", "Stadtwerke",
            "Sitz", "Amtsgericht", "Registergericht", "Handelsregister", "Geschäftsführer", "Geschäftsführung", "Vorsitzender",
            "Aufsichtsrat", "Vorstand", "Kundenservice", "Kundencenter", "Postfach", "Netz", "Preis", "Tarif", "Konto",
            // Austria and Switzerland
            "Jänner", "Feber", "Liegenschaft", "Akonto", "Akontozahlung", "Akontozahlungen", "Saldo", "Heizkostenabrechnung",
            "Jahresabrechnung", "Hauswart", "Hauswartung", "Hausbesorger", "Kehricht", "Warmwasser", "Kaltwasser", "Mietzins",
            "Miete", "Franken", "Rappen", "Stiege", "Top", "Tür", "Rauchfangkehrer", "Kanal", "Kanalgebühr", "Müllgebühr",
            "Verwaltungshonorar", "Rücklage", "Reparaturrücklage", "Zwischentotal", "Mieterschaft", "Vermieterschaft",
            "Bewirtschaftung", "Schlussabrechnung", "Nachforderung", "Gutschrift", "Immo", "Verwaltungen",
            // Words that follow "im", "am" or "zum" with a number and are no street: "im Anhang 3", "am Montag 12"
            "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonnabend", "Sonntag", "Woche", "Tag",
            "Quartal", "Halbjahr", "Kalenderjahr", "Abrechnungsjahr", "Geschäftsjahr", "Wirtschaftsjahr", "Vorjahr", "Folgejahr",
            "Stichtag", "Termin", "Beginn", "Anfang", "Ende", "Stand", "Anhang", "Anlage", "Abschnitt", "Absatz", "Punkt",
            "Kapitel", "Paragraph", "Position", "Standort", "Vertrag", "Kontoauszug", "Zähler", "Schreiben", "Bescheid",
        ]
    )

    /// First parts of compound labels such as "Kundennummer" or "Vertrags-Nr.".
    /// A word in front of a street name: "Eppendorfer Landstraße", "Alte Dorfstraße".
    private static let germanStreetPrefix = #"(?:(?:[A-ZÄÖÜ][a-zäöüß]+er|Alte[rn]?|Neue[rn]?|Obere[rn]?|Untere[rn]?|Große[rn]?|Kleine[rn]?|Lange[rn]?)\s)"#

    private static let germanNumberSubjects = [
        "Kunden", "Vertrags", "Vertragskonto", "Zähler", "Mieter", "Rechnungs", "Objekt", "Wohnungs", "Einheiten",
        "Steuer", "Personal", "Versicherungs", "Versicherungsschein", "Versicherten", "Mitglieds", "Akten", "Buchungs",
        "Debitoren", "Kreditoren", "Mandats", "Geschäftspartner", "Ausweis", "Policen?", "Verbrauchsstellen",
        "Abnahmestellen", "Liegenschafts", "Nutzer", "Bestell", "Auftrags", "Beleg", "Vorgangs", "Referenz",
        "Sozialversicherungs", "Rentenversicherungs", "Verwaltungs", "Abrechnungs", "Geräte", "Kassen",
        "AHV", "SV", "Firmenbuch", "Mietvertrags", "Dossier",
    ]

    private static let germanStreetSuffix =
        #"(?i:straße|strasse|str\.|weg|platz|allee|gasse|gässli|ring|damm|ufer|chaussee|steig|pfad|gürtel|zeile|kai|promenade|halde)"#
}
