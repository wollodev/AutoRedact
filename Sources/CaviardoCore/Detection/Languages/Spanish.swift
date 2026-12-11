extension Vocabulary {
    /// Spanish as used in Spain.
    static let spanish = Vocabulary(
        language: .spanish,
        ocrLanguage: "es-ES",
        numberLabels: [
            // "N.º de cliente", "Número de contrato", "Ref. catastral", "Código de usuario"
            #"(?:N[.°ºo]{1,2}\.?|N[úu]m(?:ero)?\.?|Ref(?:erencia)?\.?|C[óo]digo)\s*(?:de\sla\s|del\s|de\s)?"# + Regex.anyOf(spanishNumberSubjects),
            "DNI", "NIE", "NIF", "CIF", "CUPS", "NSS", #"Referencia\scatastral"#,
            #"Su\sreferencia"#, #"Nuestra\sreferencia"#, #"Ref(?:erencia)?\.?(?=\s*:)"#,
        ],
        nameLabels: [
            #"Nombre(?:\sy\sapellidos)?"#, "Apellidos", #"Titular(?:\sde\sla\scuenta|\sdel\scontrato)?"#,
            #"Inquilin[oa]"#, #"Arrendatari[oa]"#, #"Arrendador(?:a)?"#, #"Propietari[oa]"#, #"Destinatari[oa]"#,
            #"Beneficiari[oa]"#, "Contacto", #"Administrador(?:a)?"#, #"Asegurad[oa]"#, "Tomador", "Interesado",
            #"Trabajador(?:a)?"#, #"Emplead[oa]"#, "Paciente",
        ],
        phoneLabels: [#"Tel[ée]fono"#, #"Tfno"#, #"Tlf"#, #"M[óo]vil"#, #"Tel[ée]f"#],
        birthLabels: [#"fecha\sde\snacimiento(?:\s(?:de\sla|del)\s\p{L}+)?"#, #"nacid[oa](?:\sen\s\p{Lu}[\p{L}'’\- ]{1,30}?)?\sel"#],
        bankLabels: [#"(?-i:CCC)\b"#, #"C[óo]digo\s(?:de\s)?cuenta(?:\scliente)?"#, #"Cuenta\s(?:corriente|bancaria)"#],
        months: ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "setiembre", "octubre",
                 "noviembre", "diciembre", "ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "sept", "oct", "nov", "dic"],
        titles: [#"Sr\b\.?"#, #"Sra\b\.?"#, #"Srta\b\.?"#, "Señor", "Señora", "Señorita", "Don", "Doña", #"D\."#, #"Dña\b\.?"#, "Dª"],
        greetings: ["Estimado", "Estimada", "Estimados", "Estimadas", "Querido", "Querida", "Hola", "Apreciado", "Apreciada"],
        nameConnectors: ["y"],
        signatureWords: ["firma", #"firmad[oa]"#, "firmante"],
        closings: ["atentamente", #"saludos?"#, "cordialmente"],
        rules: [
            // Phone: 612 345 678, 91 123 45 67, 912 34 56 78
            PatternRule(.contact, #"(?<![\d.,])[6789]\d{2} \d{3} \d{3}(?![\d.,]?\d)"#),
            PatternRule(.contact, #"(?<![\d.,])9\d \d{3} \d{2} \d{2}(?![\d.,]?\d)"#),
            PatternRule(.contact, #"(?<![\d.,])[6789]\d{2} \d{2} \d{2} \d{2}(?![\d.,]?\d)"#),
            // National ID (DNI): 12345678Z
            PatternRule(.id, #"(?<![\p{L}\d])\d{8}[-\s]?[A-HJ-NP-TV-Z]\b"#),
            // Foreigner ID (NIE): X1234567L
            PatternRule(.id, #"\b[XYZ][-\s]?\d{7}[-\s]?[A-Z]\b"#),
            // Company tax ID (CIF): B12345678
            PatternRule(.id, #"\b[ABCDEFGHJNPQRSUVW][-\s]?\d{7}[-\s]?[0-9A-J]\b"#),
            // Street: "Calle Mayor 12", "C/ Alcalá, 45, 3º B", "Avda. de la Constitución 8"
            PatternRule(.address, #"\b\#(spanishStreetType)\s*\#(Patterns.romanceStreetName),?\s*(?:(?i:n[ºo°]\.?|n[úu]m\.?)\s*)?\d{1,3}[A-Za-z]?(?![.,]?\d)(?:\s?[-–]\s?\d{1,3})?\#(spanishFloorAndDoor)"#),
        ],
        stopWords: [
            "Señor", "Señora", "Señores", "Estimado", "Estimada", "Estimados", "Querido", "Querida", "Hola", "Cliente",
            "Clienta", "Inquilino", "Inquilina", "Propietario", "Propietaria", "Titular", "Factura", "Recibo", "Liquidación",
            "Gastos", "Comunidad", "Alquiler", "Renta", "Importe", "Saldo", "Total", "Subtotal", "Pago", "Pagos", "Cuota",
            "Cuotas", "Periodo", "Período", "Página", "Referencia", "Asunto", "Agua", "Calefacción", "Electricidad", "Luz",
            "Gas", "Basura", "Basuras", "Limpieza", "Ascensor", "Seguro", "Impuesto", "Impuestos", "Tasa", "Vencimiento",
            "Gracias", "Atentamente", "Saludos", "Cordiales", "Nosotros", "Usted", "Ustedes", "Los", "Las", "Una", "Para",
            "Con", "Por", "Del", "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre",
            "Octubre", "Noviembre", "Diciembre", "Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo",
            "Año", "Mes", "Meses", "Días", "Litros", "Unidades", "Personas", "Vivienda", "Piso", "Edificio", "Finca",
            "Administración", "Administrador", "Gestión", "Inmobiliaria", "Sociedad", "Servicio", "Servicios", "Teléfono",
            "Correo", "Dirección", "Banco", "Cuenta", "Contrato", "Expediente", "Aviso", "Don", "Doña",
        ]
    )

    /// What a number belongs to, in labels such as "N.º de cliente" or "Número de contrato".
    private static let spanishNumberSubjects = [
        "cliente", "contrato", "cuenta", "factura", #"p[óo]liza"#, "expediente", "suministro", "contador", "abonado",
        "socio", #"afiliaci[óo]n(?:\s(?:a\sla\s)?Seguridad\sSocial)?"#, "pedido", #"identificaci[óo]n"#, #"inquilin[oa]"#, "referencia", "catastral",
        #"seguridad\ssocial"#, "serie", "colegiado", "usuario", "mandato", "recibo", "finca", "vivienda",
    ]

    private static let spanishStreetType =
        #"(?:(?i:calle|avenida|avda\.?|paseo|plaza|pza\.?|carrer|ronda|camino|travesía|travesia|carretera|ctra\.?|rambla|glorieta|urbanización|urb\.)|C/|c/|Av\.|Pl\.|Pº)"#

    /// The floor and door after a house number: ", 3º B", ", 2ª izq.", ", esc. A, puerta 4".
    private static let spanishFloorAndDoor =
        #"(?:,?\s*\d{1,2}\s?[ºª°]\s?(?:[A-Za-z]\b|(?i:izquierda|izq|izda|derecha|dcha|der|centro|ext|int)\b\.?)?)?(?:,?\s*(?i:piso|planta|puerta|esc\.?|escalera|bajo|ático|bloque|portal)\s?\w{1,3}\b)*"#
}
