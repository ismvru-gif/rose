import SwiftUI
import Observation

/// Tout ce que l'élève a personnalisé. Les écrans se mettent à jour tout seuls, les widgets aussi.
@Observable
final class Appearance {
    static let shared = Appearance()

    // MARK: Couleurs, police, thème (partagés avec les widgets)

    var look: SharedLook = RoseShared.load(SharedLook.self, "style") ?? SharedLook() {
        didSet {
            guard look != oldValue else { return }
            RoseShared.save(look, "style")
            apply()
            WidgetBridge.changed()
        }
    }

    // MARK: Fond

    enum Backdrop: String, CaseIterable, Identifiable {
        case halo, aurora, surprise, waves, stars, plain, photo
        var id: String { rawValue }
        var title: String {
            switch self {
            case .halo: "Halo"
            case .aurora: "Aurore"
            case .surprise: "Surprise"
            case .waves: "Vagues"
            case .stars: "Étoiles"
            case .plain: "Uni"
            case .photo: "Ma photo"
            }
        }
    }

    var backdrop: Backdrop = Backdrop(rawValue: UserDefaults.standard.string(forKey: "rose.fond") ?? "") ?? .halo {
        didSet { UserDefaults.standard.set(backdrop.rawValue, forKey: "rose.fond") }
    }
    /// Le dé du fond « Surprise » : même nombre, même dégradé.
    var seed: Int = UserDefaults.standard.object(forKey: "rose.fond.de") as? Int ?? 7 {
        didSet { UserDefaults.standard.set(seed, forKey: "rose.fond.de") }
    }
    /// Voile posé sur la photo, pour que le texte reste lisible.
    var veil: Double = UserDefaults.standard.object(forKey: "rose.fond.voile") as? Double ?? 0.55 {
        didSet { UserDefaults.standard.set(veil, forKey: "rose.fond.voile") }
    }
    var blur: Double = UserDefaults.standard.object(forKey: "rose.fond.flou") as? Double ?? 8 {
        didSet { UserDefaults.standard.set(blur, forKey: "rose.fond.flou") }
    }
    private(set) var photo: UIImage? = UIImage(contentsOfFile: Appearance.photoURL.path)

    private static var photoURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("fond.jpg")
    }

    /// Garde une copie réduite de la photo, sur l'iPhone seulement.
    func setPhoto(_ image: UIImage?) {
        guard let image else {
            photo = nil
            try? FileManager.default.removeItem(at: Self.photoURL)
            if backdrop == .photo { backdrop = .halo }
            return
        }
        let scale = min(1, 1600 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        try? FileManager.default.createDirectory(at: Self.photoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? small.jpegData(compressionQuality: 0.85)?.write(to: Self.photoURL, options: .atomic)
        photo = small
        backdrop = .photo
    }

    // MARK: Matières

    private(set) var subjects: [String: SubjectStyle] = RoseShared.load([String: SubjectStyle].self, "matieres") ?? [:]
    var showsEmojis: Bool = UserDefaults.standard.object(forKey: "rose.emojis") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showsEmojis, forKey: "rose.emojis"); WidgetBridge.changed() }
    }

    func setSubject(_ raw: String, _ style: SubjectStyle) {
        subjects[SubjectText.key(raw)] = style.isEmpty ? nil : style
        RoseShared.save(subjects, "matieres")
        WidgetBridge.changed()
    }

    func resetSubjects() {
        subjects = [:]
        RoseShared.save(subjects, "matieres")
        WidgetBridge.changed()
    }

    // MARK: Onglets

    var hiddenTabs: Set<String> = Set((UserDefaults.standard.string(forKey: "rose.onglets.caches") ?? "").split(separator: ",").map(String.init)) {
        didSet { UserDefaults.standard.set(hiddenTabs.sorted().joined(separator: ","), forKey: "rose.onglets.caches") }
    }
    var showsTabNames: Bool = UserDefaults.standard.object(forKey: "rose.onglets.noms") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showsTabNames, forKey: "rose.onglets.noms") }
    }
    var shrinksTabBar: Bool = UserDefaults.standard.bool(forKey: "rose.onglets.reduits") {
        didSet { UserDefaults.standard.set(shrinksTabBar, forKey: "rose.onglets.reduits") }
    }

    // MARK: Notes et emploi du temps

    enum GradeScale: String, CaseIterable, Identifiable {
        case twenty, ten, percent, letters
        var id: String { rawValue }
        var title: String {
            switch self {
            case .twenty: "Sur 20"
            case .ten: "Sur 10"
            case .percent: "En %"
            case .letters: "En lettres"
            }
        }
    }
    var gradeScale: GradeScale = GradeScale(rawValue: UserDefaults.standard.string(forKey: "rose.notes.echelle") ?? "") ?? .twenty {
        didSet { UserDefaults.standard.set(gradeScale.rawValue, forKey: "rose.notes.echelle") }
    }
    var weekView: Bool = UserDefaults.standard.bool(forKey: "rose.edt.semaine") {
        didSet { UserDefaults.standard.set(weekView, forKey: "rose.edt.semaine") }
    }
    var vibrates: Bool = UserDefaults.standard.object(forKey: "rose.vibrations") as? Bool ?? true {
        didSet { UserDefaults.standard.set(vibrates, forKey: "rose.vibrations") }
    }

    // MARK: Appliquer aux barres d'iOS

    /// Le thème et la police des grands titres ne suivent pas SwiftUI : on les donne aux fenêtres.
    func apply() {
        let style: UIUserInterfaceStyle = switch look.mode { case .dark: .dark; case .light: .light; case .auto: .unspecified }
        let large = Self.uiFont(look.letters, size: 34, weight: .bold)
        let inline = Self.uiFont(look.letters, size: 17, weight: .semibold)
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: large]
        bar.titleTextAttributes = [.font: inline]
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = style
                Self.bars(in: window) { $0.largeTitleTextAttributes = [.font: large]; $0.titleTextAttributes = [.font: inline] }
            }
        }
    }

    private static func bars(in view: UIView, _ change: (UINavigationBar) -> Void) {
        if let bar = view as? UINavigationBar { change(bar) }
        for child in view.subviews { bars(in: child, change) }
    }

    private static func uiFont(_ letters: SharedLook.Letters, size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight, width: letters == .wide ? .expanded : letters == .narrow ? .condensed : .standard)
        let design: UIFontDescriptor.SystemDesign = switch letters { case .round: .rounded; case .serif: .serif; case .mono: .monospaced; default: .default }
        return base.fontDescriptor.withDesign(design).map { UIFont(descriptor: $0, size: size) } ?? base
    }

    // MARK: Accents proposés

    static let accents: [(name: String, hex: String)] = [
        ("Rose", "#FF459D"), ("Corail", "#FF6B5E"), ("Cerise", "#FF3355"), ("Mandarine", "#FF9130"), ("Soleil", "#FFC53D"), ("Citron vert", "#A6E22E"),
        ("Menthe", "#2EE6A6"), ("Lagon", "#22D3EE"), ("Ciel", "#4DA3FF"), ("Indigo", "#7C7CFF"), ("Lavande", "#B57BFF"), ("Perle", "#E7E3EC"),
    ]
}

/// Matières telles que l'élève les a personnalisées.
enum Subjects {
    static func style(_ raw: String) -> SubjectStyle? { Appearance.shared.subjects[SubjectText.key(raw)] }

    /// Nom choisi, sinon celui de Pronote en plus lisible.
    static func name(_ raw: String) -> String { style(raw)?.name ?? SubjectText.pretty(raw) }

    static func emoji(_ raw: String) -> String? {
        guard Appearance.shared.showsEmojis else { return nil }
        return style(raw)?.emoji ?? SubjectText.emoji(for: raw)
    }

    /// « 📐 Mathématiques »
    static func title(_ raw: String) -> String { [emoji(raw), name(raw)].compactMap { $0 }.joined(separator: " ") }

    static func hex(_ raw: String, _ pronote: String?) -> String? {
        style(raw)?.color ?? pronote ?? SchoolColors.known[SubjectText.key(raw)]
    }

    static func color(_ raw: String, _ pronote: String?) -> Color {
        guard let rgb = RGB(hex: hex(raw, pronote)) else { return .rose }
        return Color.adaptive(rgb)
    }
}

/// Couleurs vues dans l'emploi du temps : elles servent aux contrôles, que Pronote envoie sans couleur.
enum SchoolColors {
    static var known: [String: String] = [:]
    static func learn(_ pairs: [(String, String?)]) {
        for (subject, color) in pairs { if let color, RGB(hex: color) != nil { known[SubjectText.key(subject)] = color } }
    }
}
