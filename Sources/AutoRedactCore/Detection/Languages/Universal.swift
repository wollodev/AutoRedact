extension Vocabulary {
    /// Formats and words that do not belong to one language: IBANs, card numbers, e-mail addresses,
    /// international phone numbers, five-digit postcodes.
    static let universal = Vocabulary(
        phoneLabels: ["Tel", "Fax", "Mobile", "Phone"],
        titles: [#"Dr\."#, #"Prof\."#],
        nameConnectors: ["&"],
        rules: [
            // IBAN: DE89 3704 0044 0532 0130 00
            PatternRule(.bank, #"\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{4}){2,7}(?:\s?\d{1,3})?(?![A-Za-z0-9])"#),
            // BIC: COBADEFFXXX
            PatternRule(.bank, #"(?i)\b(?:BIC|SWIFT)(?:-Code)?\s*:?\s*([A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?)\b"#, group: 1),
            // Card number: 1234 5678 9012 3456
            PatternRule(.bank, #"(?<![\d.,])(?:\d{4}[ \-]){3}\d{4}(?![\d.,]\d)"#),
            // E-mail address
            PatternRule(.contact, #"[A-Za-z0-9._%+\-]+\s?@\s?[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#),
            // Phone with country code: +49 221 1234567, 0044 20 7946 0958
            PatternRule(.contact, #"(?<![\d.,])(?:\+\d{1,3}|00(?:49|43|41|44|33|34|39|31|32|352|1))[\d /().\-]{6,}\d"#),
            // National phone number in groups: 020 7946 0958, 0221 1234567
            PatternRule(.contact, #"(?<![\d.,£$€])0\d{2,4}[ ]\d{3,4}[ ]?\d{3,4}(?![\d.,]\d)"#),
            // Postcode and town: 50667 Köln, 75002 Paris, 28013 Madrid
            PatternRule(.address, Patterns.fiveDigitPostcodeAndTown, isValid: RuleCheck.townIsNoStopWord),
        ],
        stopWords: ["EUR", "USD", "GBP", "CHF", "IBAN", "BIC", "Euro", "Euros", "Total", "Dr.", "Prof.", "Fax", "Tel", "Phone", "Mobile", "Mobil",
                    // Legal forms
                    "AG", "GmbH", "KG", "OHG", "SE", "UG", "SA", "SAS", "SARL", "SL", "SRL", "SPA", "BV", "NV", "VOF", "PLC", "LLP",
                    "LLC", "LTD", "INC", "Ltd", "Inc", "Corp", "GbR", "eG", "EV"]
    )
}
