import SwiftUI

// Partagé par l'app et les widgets : couleurs, matières, police.

enum RoseShared {
    static let group = "group.com.ismvrugif.rose"
    /// Réglages lus aussi par les widgets.
    static let defaults = UserDefaults(suiteName: group) ?? .standard

    static var folder: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    static func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(name + ".json")) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, _ name: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(value) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: folder.appendingPathComponent(name + ".json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// Une couleur en rouge, vert, bleu : de quoi calculer les contrastes.
struct RGB: Hashable {
    var r, g, b: Double

    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    init?(hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespaces) else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt64(s, radix: 16) else { return nil }
        self.init(Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    init(_ color: Color) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(min(max(r, 0), 1), min(max(g, 0), 1), min(max(b, 0), 1))
    }

    var hex: String { String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded())) }
    var color: Color { Color(red: r, green: g, blue: b) }

    var luminance: Double {
        func line(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * line(r) + 0.7152 * line(g) + 0.0722 * line(b)
    }

    func mixed(with other: RGB, _ amount: Double) -> RGB {
        RGB(r + (other.r - r) * amount, g + (other.g - g) * amount, b + (other.b - b) * amount)
    }

    /// Assez foncée pour se lire sur un fond clair.
    var onLight: RGB {
        var c = self
        for _ in 0..<30 where c.luminance > 0.18 { c = c.mixed(with: RGB(0, 0, 0), 0.07) }
        return c
    }

    /// Assez claire pour se lire sur un fond noir.
    var onDark: RGB {
        var c = self
        for _ in 0..<30 where c.luminance < 0.16 { c = c.mixed(with: RGB(1, 1, 1), 0.08) }
        return c
    }

    func adapted(to scheme: ColorScheme) -> Color { (scheme == .dark ? onDark : onLight).color }

    /// Texte posé sur cette couleur : noir ou blanc, le plus lisible des deux.
    var ink: Color { luminance > 0.2 ? .black : .white }
}

/// Style choisi par l'élève, transmis aux widgets.
struct SharedLook: Codable, Hashable {
    enum Mode: String, Codable, CaseIterable, Identifiable {
        case dark, light, auto
        var id: String { rawValue }
        var title: String { switch self { case .dark: "Sombre"; case .light: "Clair"; case .auto: "Auto" } }
        var icon: String { switch self { case .dark: "moon.fill"; case .light: "sun.max.fill"; case .auto: "circle.lefthalf.filled" } }
    }

    enum Letters: String, Codable, CaseIterable, Identifiable {
        case classic, round, serif, mono, wide, narrow
        var id: String { rawValue }
        var title: String {
            switch self {
            case .classic: "Classique"
            case .round: "Ronde"
            case .serif: "Élégante"
            case .mono: "Machine"
            case .wide: "Large"
            case .narrow: "Fine"
            }
        }
        var design: Font.Design {
            switch self {
            case .round: .rounded
            case .serif: .serif
            case .mono: .monospaced
            default: .default
            }
        }
        var width: Font.Width {
            switch self {
            case .wide: .expanded
            case .narrow: .condensed
            default: .standard
            }
        }
    }

    var accent = "#FF459D"
    var mode = Mode.dark
    var letters = Letters.classic

    var accentRGB: RGB { RGB(hex: accent) ?? RGB(1, 0.271, 0.616) }
}

// MARK: - Matières

struct SubjectStyle: Codable, Hashable {
    var name: String?
    var emoji: String?
    var color: String?
    var isEmpty: Bool { name == nil && emoji == nil && color == nil }
}

enum SubjectText {
    /// « HISTOIRE-GÉOGRAPHIE » et « Histoire-Geographie » sont la même matière.
    static func key(_ raw: String) -> String {
        raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static let acronyms: Set<String> = ["svt", "eps", "ses", "snt", "nsi", "lca", "hlp", "emc", "ap", "cdi", "dnl", "si", "lv1", "lv2", "lv3",
                                                "lva", "lvb", "lvc", "llce", "hggsp", "sti2d", "stmg", "amc", "tp", "td", "hda", "epi", "cm"]
    private static let small: Set<String> = ["de", "des", "du", "la", "le", "les", "et", "en", "a", "au", "aux", "d", "l"]

    /// « ANGLAIS LV1 » → « Anglais LV1 » ; un nom déjà écrit en minuscules n'est pas touché.
    /// Pronote écrit souvent les matières en majuscules sans accents : on les remet.
    private static let accents = [
        "mathematiques": "mathématiques", "mathematique": "mathématique", "francais": "français", "geographie": "géographie", "geopolitique": "géopolitique",
        "education": "éducation", "economie": "économie", "economiques": "économiques", "economique": "économique", "litterature": "littérature",
        "theatre": "théâtre", "cinema": "cinéma", "numerique": "numérique", "numeriques": "numériques", "ingenieur": "ingénieur", "specialite": "spécialité",
        "personnalise": "personnalisé", "personnalisee": "personnalisée", "etude": "étude", "etudes": "études", "metiers": "métiers", "sante": "santé",
        "hebreu": "hébreu", "antiquite": "antiquité", "complementaires": "complémentaires", "experimentales": "expérimentales", "generale": "générale",
        "regionale": "régionale", "developpement": "développement", "ecologie": "écologie", "electronique": "électronique", "energie": "énergie",
        "etranger": "étranger", "etrangere": "étrangère", "etrangeres": "étrangères", "eleves": "élèves", "securite": "sécurité", "europeenne": "européenne",
    ]

    static func pretty(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text == text.uppercased(), text.count > 1 else { return text.prefix(1).uppercased() + text.dropFirst() }
        var result = "", word = "", first = true
        func flush() {
            guard !word.isEmpty else { return }
            var low = word.lowercased(with: Locale(identifier: "fr_FR"))
            low = accents[low] ?? low
            if acronyms.contains(low) { result += low.uppercased() }
            else if small.contains(low), !first { result += low }
            else { result += low.prefix(1).uppercased() + low.dropFirst() }
            word = ""; first = false
        }
        for c in text { if c.isLetter || c.isNumber { word.append(c) } else { flush(); result.append(c) } }
        flush()
        return result
    }

    private static let emojis: [(words: [String], emoji: String)] = [
        (["math"], "📐"), (["physique chimie", "phys", "chimie"], "🧪"), (["svt", "sciences vie", "sciences de la vie", "biolog"], "🌱"),
        (["eps", "ed physique", "education physique", "sport"], "🏃"), (["histoire", "geograph", "hist geo", "hggsp"], "🌍"), (["emc", "moral", "civique"], "⚖️"),
        (["francais", "litterature", "lettres", "hlp"], "📖"), (["philo"], "🤔"), (["anglais", "llce", "amc", "english"], "🇬🇧"), (["espagnol"], "🇪🇸"),
        (["allemand"], "🇩🇪"), (["italien"], "🇮🇹"), (["portugais"], "🇵🇹"), (["arabe"], "🪶"), (["chinois"], "🇨🇳"), (["japonais"], "🇯🇵"), (["russe"], "🪆"),
        (["latin", "grec", "lca"], "🏛️"), (["ses", "economi", "social"], "📈"), (["snt", "nsi", "informatique", "numerique"], "💻"),
        (["techno", "ingenieur", "sti2d"], "⚙️"), (["arts plastiques", "art"], "🎨"), (["musique", "musical", "chant"], "🎵"), (["theatre"], "🎭"),
        (["cinema", "audiovisuel"], "🎬"), (["danse"], "💃"), (["gestion", "management", "droit", "stmg"], "💼"), (["vie de classe"], "💬"),
        (["accompagnement", "aide", "soutien", "devoirs faits"], "🤝"), (["orientation"], "🧭"), (["permanence", "etude"], "🤫"), (["science"], "🔬"),
    ]

    /// Un emoji proposé d'office, que l'élève peut changer.
    static func emoji(for raw: String) -> String? {
        let key = " " + self.key(raw)
        // « Éducation physique » passe avant « physique-chimie ».
        if key.contains(" ed physique") || key.contains("education physique") || key.contains(" eps") { return "🏃" }
        return emojis.first { $0.words.contains { key.contains(" " + $0) } }?.emoji
    }

    /// Les vingt couleurs proposées pour une matière (mêmes teintes que Papillon, app libre GPL).
    static let palette = ["#C50017", "#DA2400", "#DD6B00", "#E8901C", "#E8B048", "#6BAE00", "#37BB12", "#12BB67", "#26B290", "#26ABB2",
                          "#2DB9D8", "#009EC5", "#007FDA", "#3A56D0", "#7600CA", "#962DD8", "#B300CA", "#C50066", "#DD004A", "#DD0030"]
}
