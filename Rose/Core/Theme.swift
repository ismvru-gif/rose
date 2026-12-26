import SwiftUI

extension Color {
    /// La couleur principale choisie dans Réglages › Personnalisation (le rose #FF459D au départ).
    static var rose: Color { adaptive(Appearance.shared.look.accentRGB) }
    static var roseDeep: Color { adaptive(Appearance.shared.look.accentRGB.mixed(with: RGB(0.2, 0, 0.35), 0.28)) }
    /// Texte posé sur la couleur principale : noir ou blanc, le plus lisible.
    static var onRose: Color {
        let rgb = Appearance.shared.look.accentRGB
        return Color(uiColor: UIColor { UIColor((($0.userInterfaceStyle == .dark) ? rgb.onDark : rgb.onLight).ink) })
    }
    /// Fond d'écran nu : noir, ou presque blanc en thème clair.
    static var page: Color {
        let tint = Appearance.shared.look.accentRGB
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .black : UIColor(RGB(1, 1, 1).mixed(with: tint, 0.045).color) })
    }
    /// Feuilles pleines (quiz, réglages d'un format).
    static var panel: Color { Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.07, alpha: 1) : UIColor(white: 0.965, alpha: 1) }) }

    /// Une teinte qui reste lisible sur fond clair comme sur fond sombre.
    static func adaptive(_ rgb: RGB) -> Color {
        Color(uiColor: UIColor { UIColor((($0.userInterfaceStyle == .dark) ? rgb.onDark : rgb.onLight).color) })
    }

    init(hex: String?) {
        guard let rgb = RGB(hex: hex) else { self = .rose; return }
        self = .adaptive(rgb)
    }
}

/// Fond de tous les écrans, au choix de l'élève.
struct RoseBackground: View {
    var body: some View {
        BackdropView(style: Appearance.shared.backdrop).ignoresSafeArea()
    }
}

struct BackdropView: View {
    let style: Appearance.Backdrop
    @Environment(\.colorScheme) private var scheme

    private var accent: RGB { Appearance.shared.look.accentRGB }
    private var dark: Bool { scheme == .dark }

    var body: some View {
        ZStack {
            Color.page
            switch style {
            case .halo:
                RadialGradient(colors: [Color.rose.opacity(dark ? 0.28 : 0.20), .clear], center: .topTrailing, startRadius: 10, endRadius: 520)
                RadialGradient(colors: [Color.roseDeep.opacity(dark ? 0.14 : 0.10), .clear], center: .bottomLeading, startRadius: 10, endRadius: 480)
            case .aurora:
                mesh([shifted(-0.09), accent, shifted(0.09), shifted(0.16)], strength: dark ? 0.5 : 0.34)
            case .surprise:
                mesh(surprise, strength: dark ? 0.55 : 0.38)
            case .waves:
                waves
            case .stars:
                RadialGradient(colors: [Color.roseDeep.opacity(dark ? 0.30 : 0.16), .clear], center: .bottom, startRadius: 10, endRadius: 620)
                stars
            case .plain:
                EmptyView()
            case .photo:
                photo
            }
        }
    }

    /// La couleur principale, un peu tournée sur la roue des couleurs.
    private func shifted(_ turn: Double) -> RGB {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(accent.color).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let hue = (Double(h) + turn + 1).truncatingRemainder(dividingBy: 1)
        return RGB(Color(hue: hue, saturation: Double(s), brightness: Double(b)))
    }

    /// Quatre couleurs tirées au dé.
    private var surprise: [RGB] {
        var dice = Dice(seed: UInt64(bitPattern: Int64(Appearance.shared.seed)))
        let start = dice.next(), step = 0.06 + dice.next() * 0.16
        return (0..<4).map { RGB(Color(hue: (start + Double($0) * step).truncatingRemainder(dividingBy: 1), saturation: 0.55 + dice.next() * 0.35, brightness: 0.8 + dice.next() * 0.2)) }
    }

    private func mesh(_ colors: [RGB], strength: Double) -> some View {
        let page = dark ? RGB(0, 0, 0) : RGB(1, 1, 1)
        let c = colors.map { page.mixed(with: $0, strength).color }, base = page.mixed(with: colors[1], dark ? 0.05 : 0.04).color
        return MeshGradient(width: 3, height: 4, points: [
            [0, 0], [0.55, 0], [1, 0],
            [0, 0.28], [0.42, 0.22], [1, 0.34],
            [0, 0.62], [0.6, 0.6], [1, 0.7],
            [0, 1], [0.45, 1], [1, 1],
        ], colors: [c[0], c[1], c[2], base, c[1], c[3], base, base, base, c[3], base, c[0]])
    }

    private var waves: some View {
        Canvas { context, size in
            for i in 0..<5 {
                let y = size.height * (0.58 + Double(i) * 0.09), lift = size.height * 0.045
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y))
                for step in 0...40 {
                    let x = Double(step) / 40
                    path.addLine(to: CGPoint(x: x * size.width, y: y + sin(x * .pi * 2 * (0.8 + Double(i) * 0.12) + Double(i) * 1.3) * lift))
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height)); path.addLine(to: CGPoint(x: 0, y: size.height)); path.closeSubpath()
                context.fill(path, with: .color((i.isMultiple(of: 2) ? Color.rose : Color.roseDeep).opacity(dark ? 0.13 : 0.10)))
            }
        }
    }

    private var stars: some View {
        Canvas { context, size in
            var dice = Dice(seed: 42)
            for _ in 0..<110 {
                let x = dice.next() * size.width, y = pow(dice.next(), 1.4) * size.height, r = 0.5 + dice.next() * 1.4, glow = dice.next()
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)),
                             with: .color((glow > 0.75 ? Color.rose : Color.primary).opacity(0.18 + glow * 0.5)))
            }
        }
    }

    @ViewBuilder private var photo: some View {
        if let image = Appearance.shared.photo {
            GeometryReader { geo in
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .blur(radius: Appearance.shared.blur, opaque: true)
                    .clipped()
            }
            (dark ? Color.black : Color.white).opacity(Appearance.shared.veil)
        }
    }
}

/// Petit générateur de hasard qui redonne toujours la même suite pour le même nombre.
struct Dice {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 &+ 0x2545F4914F6CDD1D }
    mutating func next() -> Double {
        state ^= state >> 12; state ^= state << 25; state ^= state >> 27
        return Double((state &* 0x2545F4914F6CDD1D) >> 11) / Double(1 << 53)
    }
}

/// Carte en verre liquide (iOS 26).
struct GlassCard: ViewModifier {
    var tint: Color? = nil
    var radius: CGFloat = 24
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(tint.map { Glass.regular.tint($0.opacity(0.35)) } ?? Glass.regular,
                         in: .rect(cornerRadius: radius))
    }
}

extension View {
    func glassCard(tint: Color? = nil, radius: CGFloat = 24, padding: CGFloat = 16) -> some View {
        modifier(GlassCard(tint: tint, radius: radius, padding: padding))
    }
}

/// Petit badge « ÉVAL ».
struct EvalBadge: View {
    var body: some View {
        Text("ÉVAL")
            .font(.caption2.weight(.heavy))
            .tracking(0.8)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.rose, in: .capsule)
            .foregroundStyle(Color.onRose)
    }
}

@MainActor
enum Haptics {
    private static var on: Bool { Appearance.shared.vibrates }
    static func tap() { if on { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    static func success() { if on { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    static func warning() { if on { UINotificationFeedbackGenerator().notificationOccurred(.warning) } }
}

extension Date {
    static let frLocale = Locale(identifier: "fr_FR")

    func fr(_ style: Date.FormatStyle) -> String {
        formatted(style.locale(Date.frLocale))
    }

    /// « Aujourd'hui », « Demain », « Lundi 22 décembre »
    var dayLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return "Aujourd'hui" }
        if cal.isDateInTomorrow(self) { return "Demain" }
        if cal.isDateInYesterday(self) { return "Hier" }
        let text = fr(.dateTime.weekday(.wide).day().month(.wide))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    var timeLabel: String { fr(.dateTime.hour().minute()) }
}

// MARK: - Bouton Réglages

/// Petit bouton ⚙️ en haut à gauche des onglets : ouvre les Réglages par-dessus.
struct SettingsButtonModifier: ViewModifier {
    @State private var show = false
    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Réglages", systemImage: "gearshape") { show = true }
                }
            }
            .sheet(isPresented: $show) {
                SettingsView(onClose: { show = false })
            }
    }
}

extension View {
    func settingsButton() -> some View { modifier(SettingsButtonModifier()) }
}
