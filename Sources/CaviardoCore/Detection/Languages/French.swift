extension Vocabulary {
    /// French as used in France, Belgium, Switzerland and Luxembourg.
    static let french = Vocabulary(
        language: .french,
        ocrLanguage: "fr-FR",
        numberLabels: [
            // "N° client", "Numéro de contrat", "Référence client", "Code abonné"
            #"(?:N[°ºo]\.?|Num[ée]ro|R[ée]f(?:[ée]rence)?\.?|Code|Identifiant)\s*(?:de\sla\s|de\s|du\s|d['’]\s?)?"# + Regex.anyOf(frenchNumberSubjects),
            // "contrat n° HAB-4471", "dossier numéro 12"
            Regex.anyOf(frenchNumberSubjects) + #"\s(?:n[°ºo]\.?|num[ée]ro)(?!\p{L})"#,
            "SIRET", "SIREN", "RUM", "ICS", "Matricule", #"Point\sde\slivraison"#, "PDL", "PCE", "Identifiant", #"Num[ée]ro\sfiscal"#,
            #"Votre\sr[ée]f[ée]rence"#, #"Notre\sr[ée]f[ée]rence"#, #"R[ée]f(?:[ée]rences?)?\.?(?=\s*:)"#,
        ],
        nameLabels: [
            #"Nom(?:\set\spr[ée]nom)?"#, #"Pr[ée]nom"#, "Locataire", "Bailleur", #"Propri[ée]taire"#,
            #"Titulaire(?:\sdu\scompte|\sdu\scontrat)?"#, "Destinataire", #"B[ée]n[ée]ficiaire"#, "Interlocuteur",
            "Gestionnaire", #"Salari[ée]e?"#, #"Employ[ée]e?"#, #"Patiente?"#, #"Assur[ée]e?"#, "Souscripteur", "Syndic", #"Occupant"#,
        ],
        phoneLabels: [#"T[ée]l[ée]phone"#, #"T[ée]l"#, "Portable", "Mobile", #"T[ée]l[ée]copie"#],
        birthLabels: [#"n[ée]e?(?:\sà\s\p{Lu}[\p{L}'’\- ]{1,30}?)?\sle"#, #"date\sde\snaissance"#],
        bankLabels: [#"Code\sbanque"#, #"Code\sguichet"#, #"Code\s[ée]tablissement"#, #"(?-i:RIB)\b"#],
        months: ["janvier", "février", "fevrier", "mars", "avril", "mai", "juin", "juillet", "août", "aout", "septembre", "octobre",
                 "novembre", "décembre", "decembre", "janv", "févr", "fevr", "avr", "juil", "sept", "oct", "nov", "déc", "dec"],
        titles: ["Monsieur", "Madame", "Mademoiselle", #"M\."#, #"Mme\b\.?"#, #"Mlle\b\.?"#, "MM\\."],
        greetings: ["Cher", "Chère", "Chers", "Chères", "Bonjour"],
        nameConnectors: ["et"],
        signatureWords: [#"signatures?"#, #"signée?"#, "signataire", "lu et approuvé", "bon pour accord"],
        closings: ["cordialement", "salutations", "bien à vous"],
        rules: [
            // Phone: 01 23 45 67 89, 06.12.34.56.78, 0612345678
            PatternRule(.contact, #"(?<![\d.,])0[1-9](?: \d{2}){4}(?![\d.,]?\d)"#),
            PatternRule(.contact, #"(?<![\d.,])0[1-9](?:\.\d{2}){4}(?![\d.,]?\d)"#),
            PatternRule(.contact, #"(?<![\d.,])0[1-9]\d{8}(?![\d.,]?\d)"#),
            // Social security number (NIR): 1 85 05 78 006 084 36
            PatternRule(.id, #"(?<!\d)[12] \d{2} \d{2} \d{2} \d{3} \d{3}(?: \d{2})?(?!\d)"#),
            // Street: "12 rue de la Paix", "3 bis, avenue des Champs-Élysées"
            PatternRule(.address, #"(?<![\d.,])\d{1,4}(?:\s?(?:bis|ter|quater|[A-Za-z])\b)?,?\s+\#(frenchStreetType)\s+\#(Patterns.romanceStreetName)\#(frenchFlat)"#),
            // Post box: BP 123, CS 40001
            PatternRule(.address, #"\b(?:BP|CS|B\.P\.)\s?\d{2,6}\b"#),
        ],
        stopWords: [
            "Mme", "Mlle", "MM",
            "Monsieur", "Madame", "Mademoiselle", "Messieurs", "Mesdames", "Cher", "Chère", "Chers", "Bonjour", "Client",
            "Cliente", "Locataire", "Locataires", "Propriétaire", "Bailleur", "Copropriétaire", "Facture", "Relevé", "Décompte",
            "Charges", "Loyer", "Montant", "Solde", "Acompte", "Acomptes", "Provision", "Provisions", "Régularisation",
            "Période", "Page", "Référence", "Objet", "Eau", "Chauffage", "Électricité", "Gaz", "Ordures", "Entretien",
            "Nettoyage", "Ascenseur", "Assurance", "Taxe", "Impôt", "Impôts", "Paiement", "Prélèvement", "Échéance",
            "Veuillez", "Merci", "Cordialement", "Salutations", "Sincères", "Nous", "Vous", "Votre", "Vos", "Notre", "Nos",
            "Les", "Des", "Une", "Pour", "Avec", "Dans", "Sur", "Janvier", "Février", "Mars", "Avril", "Mai", "Juin",
            "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre", "Lundi", "Mardi", "Mercredi", "Jeudi",
            "Vendredi", "Samedi", "Dimanche", "Année", "Mois", "Jours", "Litres", "Unités", "Personnes", "Total", "Sous-total",
            "Résidence", "Immeuble", "Appartement", "Logement", "Syndic", "Gestion", "Immobilier", "Agence", "Société",
            "Service", "Services", "Téléphone", "Courriel", "Adresse", "Banque", "Compte", "Contrat", "Dossier", "Avis",
            "Régie", "Immobilière", "Cabinet", "SARL", "SAS", "SCI", "Copropriété",
        ]
    )

    /// What a number belongs to, in labels such as "N° client" or "Numéro de contrat".
    private static let frenchNumberSubjects = [
        "client", "contrat", "compte", "facture", "dossier", "compteur", "locataire", "bail", "lot", "police",
        #"adh[ée]rent"#, "allocataire", #"abonn[ée]"#, #"s[ée]curit[ée]\ssociale"#, "fiscal", "SIRET", "SIREN", "TVA",
        "commande", "mandat", "immatriculation", "contribuable", #"r[ée]f[ée]rence"#, "logement", "usager", "quittance",
        "avis", #"s[ée]rie"#, #"point\sde\slivraison"#, "PDL", "PCE", "RUM", "ICS", #"soci[ée]taire"#, "membre",
    ]

    /// The flat after a street: ", appartement 12", ", bât. B, 3e étage".
    private static let frenchFlat =
        #"(?:,?\s*(?:(?i:appartement|appt?\.?|bâtiment|bât\.?|escalier|esc\.|porte)\s?\w{1,4}\b|\d{1,2}\s?(?:er|e|ème)\sétage))*"#

    private static let frenchStreetType =
        #"(?i:rue|avenue|av\.|boulevard|bd\.?|place|chemin|allée|impasse|quai|cours|route|square|passage|voie|faubourg|sentier|résidence|lotissement)"#
}
