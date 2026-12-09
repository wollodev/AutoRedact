extension Vocabulary {
    /// English as used in the United Kingdom and the United States.
    static let english = Vocabulary(
        language: .english,
        ocrLanguage: "en-US",
        numberLabels: [
            // "Account number", "Invoice No.", "Tenant ID", "Customer #"
            Regex.anyOf(englishNumberSubjects) + #"\s?(?:(?:number|num|nbr|no|id|code|reference|ref|reg)\b\.?|[#])"#,
            #"(?-i:SSN|NINO|TIN|EIN|UTR|MPAN|MPRN)\b"#, #"NI\sNumber"#, #"Tax\sID"#,
            #"Our\sref(?:erence)?\b\.?"#, #"Your\sref(?:erence)?\b\.?"#, #"Ref\b\.?(?=\s*[:#])"#,
        ],
        nameLabels: [
            #"Full\sname"#, #"First\sname"#, #"Last\sname"#, "Surname", "Tenant", "Landlord",
            #"Account\sholder"#, #"Account\sname"#, "Owner", "Recipient", "Payee", "Beneficiary",
            #"Contact(?:\sperson|\sname)?"#, #"Customer(?:\sname)?"#, #"Client(?:\sname)?"#, #"Attn\.?"#, "Attention",
            #"Policy\s?holder"#, "Insured", "Patient", "Employee", #"Bill(?:ed)?\sto"#, #"Ship(?:ped)?\sto"#, #"Sold\sto"#,
            #"Prepared\sfor"#, #"Prepared\sby"#, #"Issued\sto"#, #"Signed(?:\sby)?"#, #"Authori[sz]ed\sby"#,
            "Occupier", "Resident", "Lessee", "Lessor",
        ],
        phoneLabels: ["Telephone", "Cell", "Ph"],
        birthLabels: [#"date\sof\sbirth"#, #"D\.?O\.?B\.?"#, #"born(?:\son)?"#, #"birth\s?date"#],
        // "Account number" is left to the number labels: on a bill it is the customer's number.
        bankLabels: [#"Sort\s?code"#, #"Routing(?:\s(?:transit\s)?(?:number|no\b\.?|[#]))?"#, #"ABA(?:\s(?:number|no\b\.?))?"#,
                     #"Bank\scode"#, #"(?-i:BSB)\b"#],
        months: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
                 "December", "Jan", "Feb", "Mar", "Apr", "Jun", "Jul", "Aug", "Sep", "Sept", "Oct", "Nov", "Dec"],
        titles: [#"Mr\b\.?"#, #"Mrs\b\.?"#, #"Ms\b\.?"#, "Miss", #"Mx\b\.?"#, "Messrs"],
        greetings: ["Dear", "Hello", "Hi"],
        nameConnectors: ["and"],
        signatureWords: [#"signatures?"#, "signed", "sign here", #"signator(?:y|ies)"#],
        closings: [#"(?:yours\s+)?(?:sincerely|faithfully|truly)"#, #"(?:kind|kindest|best|warm)\s+regards"#, #"^\s*regards"#, "best wishes", "respectfully"],
        rules: [
            // UK sort code: 20-45-77
            PatternRule(.bank, #"(?i)\bsort\s?code\s*:?\s*(\d{2}[- ]?\d{2}[- ]?\d{2})(?!\d)"#, group: 1),
            // UK sort code directly followed by the account number: "20-45-77 55779911"
            PatternRule(.bank, #"(?<![\d\-])\d{2}-\d{2}-\d{2}\s+\d{8}(?!\d)"#),
            // Account number in running text: "account 31926819"
            PatternRule(.bank, #"(?i)\b(?:account|acct\.?|a/c)(?:\s(?:number|no\.?))?\s*:?\s*(\d{7,12})(?!\d)"#, group: 1),
            // US routing number
            PatternRule(.bank, #"(?i)\b(?:routing|ABA)(?:\s(?:transit\s)?(?:number|no\.?|[#]))?\s*:?\s*(\d{9})(?!\d)"#, group: 1),
            // US phone: (555) 123-4567, 555-123-4567
            PatternRule(.contact, #"\(\d{3}\)\s?\d{3}[ .\-]\d{4}(?!\d)"#),
            PatternRule(.contact, #"(?<![\d.,\-])\d{3}[.\-]\d{3}[.\-]\d{4}(?![\d\-])"#),
            // US social security number: 123-45-6789
            PatternRule(.id, #"(?<![\d\-])\d{3}-\d{2}-\d{4}(?![\d\-])"#),
            // UK national insurance number: QQ 12 34 56 C
            PatternRule(.id, #"\b(?:[A-CEGHJ-PR-TW-Z]{2}|QQ)\s?\d{2}\s?\d{2}\s?\d{2}\s?[A-D]\b"#),
            // Street: "22 Baker Street", "Flat 3, 14 Maple Avenue", "742 Evergreen Terrace, Apt 2"
            PatternRule(.address, #"(?<![\d.,£$€])(?:(?i:Flat|Apt|Apartment|Unit|Suite)\.?\s\w+,?\s+)?\d{1,5}[A-Za-z]?(?:[-/]\d{1,4})?,?\s+(?:[A-Z][\w'’.\-]*\s+){1,4}?\#(englishStreetType)\b\.?(?:,?\s+(?i:Apt|Apartment|Suite|Ste|Unit|Flat)\.?\s?[#]?\s?\w+|,?\s+[#]\s?\w+)?"#),
            // PO Box 123
            PatternRule(.address, #"(?i)\bP\.?\s?O\.?\s?Box\s+\d+"#),
            // UK postcode, with the town in front if there is one: "London NW1 6XE"
            PatternRule(.address, #"(?:\b[A-Z][a-z]+(?:[\s\-][A-Z][a-z]+)?,?\s+)?\b[A-Z]{1,2}\d[A-Z\d]?\s?\d[A-Z]{2}\b"#),
            // US town, state and ZIP: "Springfield, IL 62704"
            PatternRule(.address, #"\b(?:[A-Z][a-zA-Z.\-]+\s){0,2}[A-Z][a-zA-Z.\-]+,?\s+\#(usState)\s+\d{5}(?:-\d{4})?(?!\d)"#,
                        isValid: RuleCheck.containsNoNumberLabel),
        ],
        stopWords: [
            "Dear", "Sir", "Madam", "Miss", "Customer", "Customers", "Tenant", "Tenants", "Landlord", "Resident", "Occupier",
            "Valued", "Member", "Client", "Homeowner", "Invoice", "Statement", "Subtotal", "Amount", "Balance", "Due",
            "Date", "Page", "Account", "Payment", "Payments", "Rent", "Service", "Services", "Charge", "Charges", "Water",
            "Electricity", "Energy", "Heating", "Council", "Tax", "Bill", "Billing", "Summary", "Period", "Description", "VAT",
            "Thank", "Thanks", "You", "Your", "Yours", "The", "And", "For", "With", "From", "Please", "Regards", "Sincerely",
            "Faithfully", "Kind", "Best", "January", "February", "March", "May", "June", "July", "October", "December",
            "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "Ltd", "Limited", "Inc", "LLC", "Corp",
            "Company", "Units", "Unit", "Litres", "Liters", "Gallons", "Days", "Months", "Years", "People", "Items", "Hours",
            "Insurance", "Maintenance", "Management", "Cleaning", "Garden", "Deposit", "Credit", "Debit", "Refund", "Fee", "Fees",
            "Usage", "Reading", "Previous", "Current", "Cost", "Costs", "Share", "Phone", "Email", "Notice", "Subject", "Re",
            "Mr", "Mrs", "Ms", "Mx", "Mr.", "Mrs.", "Ms.", "Team", "Department", "Office", "Support", "Hello", "Hi",
            "Property", "Properties", "Estate", "Estates", "Housing", "Group", "Holdings", "Partners", "Associates", "Lettings",
            "Homes", "Realty", "Clinic", "Hospital", "Medical", "Health", "Healthcare", "Practice", "Surgery", "Centre",
            "Center", "Bank", "University", "School", "College", "Family", "Borough", "City", "County", "Agency",
        ]
    )

    /// What a number belongs to, in labels such as "Account number" or "Invoice No.".
    private static let englishNumberSubjects = [
        "Account", #"Acct\.?"#, "A/C", "Customer", "Client", "Contract", "Agreement", "Invoice", "Bill", "Statement",
        "Reference", "Policy", #"Member(?:ship)?"#, "Meter", "Tenant", "Tenancy", "Order", "Tax", "Case", "Claim",
        "Employee", "Staff", "Payroll", "Property", "Booking", "Confirmation", "Insurance", #"Licen[sc]e"#, "Passport",
        "Registration", "Serial", "Tracking", "Transaction", "Document", "File", "Patient", "Student",
        #"Social\sSecurity"#, #"National\sInsurance"#, #"Driver'?s\sLicen[sc]e"#, "VAT", "Company", "Supply", "Service",
        "User", "Loan", "Mortgage", "Receipt", "Quote", "Ticket", "Permit", "ID",
    ]

    private static let englishStreetType =
        #"(?i:Street|St|Road|Rd|Avenue|Ave|Lane|Ln|Drive|Dr|Boulevard|Blvd|Court|Ct|Place|Pl|Square|Sq|Terrace|Way|Close|Crescent|Cres|Gardens|Grove|Parkway|Pkwy|Highway|Hwy|Circle|Cir|Trail|Mews)"#

    private static let usState =
        #"(?:AL|AK|AZ|AR|CA|CO|CT|DE|DC|FL|GA|HI|ID|IL|IN|IA|KS|KY|LA|ME|MD|MA|MI|MN|MS|MO|MT|NE|NV|NH|NJ|NM|NY|NC|ND|OH|OK|OR|PA|RI|SC|SD|TN|TX|UT|VT|VA|WA|WV|WI|WY)"#
}
