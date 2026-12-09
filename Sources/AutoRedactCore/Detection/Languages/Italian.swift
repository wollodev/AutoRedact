extension Vocabulary {
    /// Italian as used in Italy and Switzerland.
    static let italian = Vocabulary(
        language: .italian,
        ocrLanguage: "it-IT",
        numberLabels: [
            // "Codice cliente", "Numero contratto", "N. fattura", "Rif. pratica"
            #"(?:N[.°ºo]{1,2}\.?|Num(?:ero)?\.?|Codice|Cod\.|Rif(?:erimento)?\.?)\s*(?:della\s|del\s|di\s)?"# + Regex.anyOf(italianNumberSubjects),
            #"C\.\s?F\."#, #"P\.\s?IVA"#, #"Partita\sIVA"#, "POD", "PDR", "Matricola",
            #"Vostro\srif(?:erimento)?\.?"#, #"Nostro\srif(?:erimento)?\.?"#, #"Rif(?:erimento)?\.?(?=\s*:)"#,
        ],
        nameLabels: [
            #"Nome(?:\se\scognome)?"#, "Cognome", "Intestatario", #"Inquilin[oa]"#, #"Condutt(?:ore|rice)"#,
            #"Locat(?:ore|rice)"#, #"Proprietari[oa]"#, "Destinatario", "Beneficiario", "Referente",
            #"Amministra(?:tore|trice)"#, #"Assicurat[oa]"#, "Contraente", "Condomino",
            "Dipendente", #"Lavora(?:tore|trice)"#, "Paziente",
        ],
        phoneLabels: ["Telefono", #"Cellulare"#, #"Cell"#, "Recapito"],
        birthLabels: [#"data\sdi\snascita"#, #"nat[oa](?:\sa\s\p{Lu}[\p{L}'’\- ]{1,30}?)?\sil"#],
        bankLabels: [#"(?-i:ABI)\b"#, #"(?-i:CAB)\b"#, #"C/C(?:\sn\b\.?)?"#, #"Conto\scorrente(?:\sn\b\.?)?"#],
        months: ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre",
                 "novembre", "dicembre", "gen", "feb", "mar", "apr", "mag", "giu", "lug", "ago", "set", "sett", "ott", "nov", "dic"],
        titles: [
            #"Sig\.ra"#, #"Sig\.na"#, #"Sigg\."#, #"Sig\."#, "Signora", "Signorina", "Signor",
            #"Dott\.ssa"#, #"Dott\."#, #"Avv\."#, #"Geom\."#, #"Rag\."#, #"Prof\.ssa"#,
        ],
        greetings: ["Gentile", "Gentili", "Egregio", #"Egr\."#, #"Gent\.mo"#, #"Gent\.ma"#, "Caro", "Cara", "Buongiorno", "Spettabile"],
        nameConnectors: ["e"],
        signatureWords: ["firma", #"firmat[oa]"#, "firmatario", "in fede"],
        closings: ["saluti", "cordialmente"],
        rules: [
            // Mobile phone: 333 123 4567, 3471234567
            PatternRule(.contact, #"(?<![\d.,])3\d{2}[ .]?\d{3}[ .]?\d{4}(?![\d.,]?\d)"#),
            // Landline: 06 12345678, 0461 123456
            PatternRule(.contact, #"(?<![\d.,])0\d{1,3} \d{6,8}(?![\d.,]?\d)"#),
            // Tax code (codice fiscale): RSSMRA85T10A562S
            PatternRule(.id, #"\b[A-Z]{6}\d{2}[A-EHLMPRST]\d{2}[A-Z]\d{3}[A-Z]\b"#),
            // Street: "Via Roma 12", "Piazza del Duomo 1", "Corso Vittorio Emanuele II, 10/A"
            PatternRule(.address, #"\b\#(italianStreetType)\s+\#(Patterns.romanceStreetName),?\s*(?:(?i:n[°º]|n\.)\s*)?\d{1,3}(?:\s?/\s?[A-Za-z0-9]{1,3}\b|[A-Za-z]\b)?(?![.,]?\d)(?:,?\s*(?i:int\.?|interno|scala|sc\.|piano)\s?\w{1,3}\b)*"#),
        ],
        stopWords: [
            "Signor", "Signora", "Signori", "Gentile", "Gentili", "Egregio", "Caro", "Cara", "Buongiorno", "Spettabile",
            "Cliente", "Clienti", "Inquilino", "Inquilina", "Proprietario", "Condomino", "Condomini", "Fattura", "Bolletta",
            "Rendiconto", "Conguaglio", "Spese", "Condominio", "Affitto", "Canone", "Importo", "Saldo", "Totale", "Subtotale",
            "Pagamento", "Pagamenti", "Rata", "Rate", "Acconto", "Acconti", "Periodo", "Pagina", "Riferimento", "Oggetto",
            "Acqua", "Riscaldamento", "Elettricità", "Luce", "Gas", "Rifiuti", "Pulizia", "Pulizie", "Ascensore",
            "Assicurazione", "Imposta", "Imposte", "Tassa", "Scadenza", "Grazie", "Cordiali", "Distinti", "Saluti", "Noi",
            "Lei", "Voi", "Gli", "Una", "Per", "Con", "Del", "Della", "Gennaio", "Febbraio", "Marzo", "Aprile", "Maggio",
            "Giugno", "Luglio", "Agosto", "Settembre", "Ottobre", "Novembre", "Dicembre", "Lunedì", "Martedì", "Mercoledì",
            "Giovedì", "Venerdì", "Sabato", "Domenica", "Anno", "Mese", "Mesi", "Giorni", "Litri", "Unità", "Persone",
            "Appartamento", "Immobile", "Edificio", "Stabile", "Amministrazione", "Amministratore", "Gestione",
            "Immobiliare", "Società", "Servizio", "Servizi", "Telefono", "Indirizzo", "Banca", "Conto", "Contratto",
            "Pratica", "Avviso", "Ditta", "Studio",
        ]
    )

    /// What a number belongs to, in labels such as "Codice cliente" or "Numero contratto".
    private static let italianNumberSubjects = [
        "cliente", "contratto", "conto", "fattura", "polizza", "pratica", "utente", "utenza", "fiscale", "fornitura",
        "contatore", "matricola", "ordine", "riferimento", "inquilino", "condomino", "serie", "documento", "protocollo",
        "tessera", "socio", "mandato", "identificativo", "previdenza\\ssociale",
    ]

    /// Short common words such as "via" and "corso" only count when capitalized, as in an address.
    private static let italianStreetType =
        #"(?:Via|VIA|Viale|VIALE|V\.le|Piazza|PIAZZA|P\.zza|Piazzale|Corso|CORSO|C\.so|Largo|Vicolo|Strada|Lungomare|Lungotevere|Contrada|Salita|Traversa|Borgo|Località|Loc\.|Frazione|Fraz\.)"#
}
