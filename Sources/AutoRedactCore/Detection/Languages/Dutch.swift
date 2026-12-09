extension Vocabulary {
    /// Dutch as used in the Netherlands and Belgium.
    static let dutch = Vocabulary(
        language: .dutch,
        ocrLanguage: "nl-NL",
        numberLabels: [
            // "Klantnummer", "Contract-nr.", "Polisnummer", "Betalingskenmerk"
            Regex.anyOf(dutchNumberSubjects) + #"[\s\-]?(?:nummer|nr\.?|no\.?|ID|code|kenmerk)"#,
            "BSN", #"KvK(?:-?nummer|-?nr\.?)?"#, #"BTW(?:-?nummer|-?nr\.?|-?id)"#, #"EAN(?:-?code)?(?:\saansluiting)?"#, #"Incassant-?ID"#,
            #"Uw\skenmerk"#, #"Ons\skenmerk"#, "Betalingskenmerk", "Machtigingskenmerk", "Kenmerk", "Referentie",
        ],
        nameLabels: [
            "Naam", "Voornaam", "Achternaam", "Huurder", "Verhuurder", "Eigenaar", "Rekeninghouder", "Tenaamstelling",
            "Ontvanger", "Begunstigde", "Contactpersoon", "Behandelaar", "Beheerder", "Verzekerde", "Verzekeringnemer",
            "Bewoner", "Werknemer", "Medewerker", "Patiënt", #"T\.n\.v\."#, #"Ten\sname\svan"#,
        ],
        phoneLabels: ["Telefoon", "Mobiel", "GSM", "Telefoonnummer"],
        birthLabels: ["geboortedatum", #"geboren\sop"#],
        bankLabels: [#"(?:Bank)?rekening(?:nummer|nr\b\.?)"#, "Bankrekening", "Gironummer"],
        months: ["januari", "februari", "maart", "april", "mei", "juni", "juli", "augustus", "september", "oktober", "november",
                 "december", "jan", "feb", "mrt", "apr", "jun", "jul", "aug", "sep", "sept", "okt", "nov", "dec"],
        titles: [#"[Dd]e\sheer"#, #"Dhr\b\.?"#, "Mevrouw", "mevrouw", #"Mevr\b\.?"#, #"Mw\b\.?"#, "Meneer", "heer", #"Drs\."#, #"Ir\."#],
        greetings: ["Geachte", "Beste", "Hallo"],
        nameConnectors: ["en"],
        signatureWords: ["handtekening", "ondertekening", "ondertekend", "getekend"],
        closings: [#"vriendelijke\s+groet(?:en)?"#, "hoogachtend", "groeten"],
        rules: [
            // Phone: 06-12345678, 020-1234567, 0113-123456
            PatternRule(.contact, #"(?<![\d.,\-])0\d{1,3}-\d{6,8}(?![\d\-])"#),
            // Account holder without a colon: "t.n.v. J. de Vries"
            PatternRule(.name, #"(?i:t\.n\.v\.|ten\sname\svan)\s+((?:\#(Patterns.initials))?\#(Patterns.nameParticle)?\#(Patterns.nameWord)(?:\s+\#(Patterns.nameParticle)?\#(Patterns.nameWord))?)"#, group: 1),
            // Street as one word: "Kalverstraat 92", "Prinsengracht 263-A"
            PatternRule(.address, #"\b\p{Lu}[\p{L}\-.]*\#(dutchStreetSuffix)\s+\#(Patterns.houseNumber)(?:\s(?:bis|hs)\b)?"#),
            // Street with a preposition: "Laan van Meerdervoort 12"
            PatternRule(.address, #"\b(?:Laan|Plein|Straat|Weg|Kade|Singel|Gracht)\s(?:van|der|de|den|het|op)\s(?:\p{L}+\s){0,2}\p{Lu}[\p{L}\-]+\s+\#(Patterns.houseNumber)"#),
            // Postcode and town: "1012 AB Amsterdam"
            PatternRule(.address, #"(?<![\d.,])[1-9]\d{3}\s?[A-Z]{2}\s+\p{Lu}[\p{L}'’\-]+(?:\s\p{Lu}[\p{L}'’\-]+)?"#,
                        isValid: { match, lexicon in
                            guard let town = match.split(separator: " ").last, !lexicon.isStopWord(town) else { return false }
                            // "1200 KM" is usually a distance; a postcode like that only counts at the start
                            // of a line or after a comma, as in "Hooigracht 55, 2312 KM Leiden".
                            let textBefore = match.base[..<match.startIndex].trimmingCharacters(in: .whitespaces)
                            return !Regex.isMatch(#"^\d{4}\s?\#(notAPostcodeSuffix)\b"#, String(match))
                                || textBefore.isEmpty || textBefore.hasSuffix(",")
                        }),
        ],
        stopWords: [
            "Geachte", "Beste", "Hallo", "Heer", "Mevrouw", "Meneer", "Klant", "Huurder", "Huurders", "Verhuurder",
            "Eigenaar", "Bewoner", "Bewoners", "Factuur", "Nota", "Afrekening", "Jaarafrekening", "Eindafrekening",
            "Servicekosten", "Stookkosten", "Huur", "Bedrag", "Saldo", "Totaal", "Subtotaal", "Betaling", "Betalingen",
            "Voorschot", "Voorschotten", "Termijn", "Periode", "Pagina", "Kenmerk", "Referentie", "Betreft", "Onderwerp",
            "Water", "Verwarming", "Elektriciteit", "Stroom", "Gas", "Afval", "Schoonmaak", "Lift", "Verzekering",
            "Belasting", "Belastingen", "Heffing", "Vervaldatum", "Bedankt", "Vriendelijke", "Groet", "Groeten",
            "Hoogachtend", "Wij", "Het", "Een", "Voor", "Met", "Van", "Januari", "Februari", "Maart", "April", "Mei",
            "Juni", "Juli", "Augustus", "September", "Oktober", "November", "December", "Maandag", "Dinsdag", "Woensdag",
            "Donderdag", "Vrijdag", "Zaterdag", "Zondag", "Jaar", "Maand", "Maanden", "Dagen", "Liter", "Eenheden",
            "Personen", "Woning", "Appartement", "Gebouw", "Complex", "Beheer", "Beheerder", "Vastgoed", "Makelaar",
            "Vereniging", "Stichting", "Dienst", "Diensten", "Telefoon", "Adres", "Bank", "Rekening", "Contract",
            "Dossier", "Bericht",
        ]
    )

    /// First parts of compound labels such as "Klantnummer" or "Polis-nr.".
    private static let dutchNumberSubjects = [
        "Klant", "Contract", "Factuur", "Relatie", "Polis", "Dossier", "Meter", "Debiteur(?:en)?", "Huurder", "Lid",
        "Lidmaatschaps", "Aansluit", "Order", "Zaak", "Personeels", "Sofi", "Burgerservice", "Betalings", "Registratie",
        "Object", "Woning", "Verzekerings", "Cliënt", "Inschrijf", "Referentie", "Volg", "Rekening", "Aanslag",
    ]

    private static let dutchStreetSuffix = #"(?i:straat|laan|plein|gracht|kade|singel|dijk|dreef|steeg|plantsoen|burgwal|steenweg|weg)"#

    /// Two capital letters after four digits are usually a postcode suffix, but not when they are a unit or legal form.
    private static let notAPostcodeSuffix = #"(?:KG|KM|KW|MW|GB|MB|TB|HL|ML|CM|MM|PS|ST|EH|EU|US|UK|VS|BV|NV|AG|AM|PM|EG|KB|CO|ID|NR)"#
}
