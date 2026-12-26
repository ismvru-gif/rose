import Foundation

/// Devine si un devoir est une évaluation à partir de son texte.
enum EvalDetector {
    private static let patterns: [String] = [
        #"\bcontr[oô]les?\b"#,
        // DS, DS1, DS n°2, D.S., DST, DSTA…
        #"(?<![\p{L}\d])d\.?\s?s\.?t?a?(?![\p{L}])"#, #"\bdm\s*sur\s*table\b"#,
        #"devoirs?\s+(sur\s+table|surveill[ée]s?|en\s+classe)"#,
        #"\binterros?\b"#, #"\binterrogations?\b"#,
        #"\b[ée]val(uation)?s?\b"#, #"\b[ée]valu[ée]e?s?\b"#,
        #"\btests?\b"#, #"\bqcm\b"#, #"\bexamens?\b"#, #"\bpartiels?\b"#,
        #"\b(bac|brevet)\s+blanc\b"#, #"\bepreuves?\b"#, #"\bépreuves?\b"#,
        // Rattrapage d'une éval ; un « cours de rattrapage » est un cours, pas une éval.
        #"(?<!cours de )\brattrapages?\b"#,
        #"\boral\b"#, #"\bexpos[ée]\b"#,
        #"\br[ée]vis(er|ions?)\b"#,
    ]

    private static let regexes: [NSRegularExpression] = patterns.compactMap {
        try? NSRegularExpression(pattern: $0, options: [.caseInsensitive])
    }

    static func isEval(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return regexes.contains { $0.firstMatch(in: text, range: range) != nil }
    }
}
