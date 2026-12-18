import SwiftUI

extension Color {
    /// Rose principal (#FF459D)
    static let rose = Color(red: 1.0, green: 0.271, blue: 0.616)
    static let roseDeep = Color(red: 0.84, green: 0.16, blue: 0.49)

    init(hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { self = .rose; return }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt64(s, radix: 16) else { self = .rose; return }
        self = Color(red: Double((v >> 16) & 0xFF) / 255,
                     green: Double((v >> 8) & 0xFF) / 255,
                     blue: Double(v & 0xFF) / 255)
    }
}

/// Fond noir avec une lueur rose discrète.
struct RoseBackground: View {
    var body: some View {
        ZStack {
            Color.black
            RadialGradient(colors: [Color.rose.opacity(0.28), .clear],
                           center: .topTrailing, startRadius: 10, endRadius: 520)
            RadialGradient(colors: [Color.roseDeep.opacity(0.14), .clear],
                           center: .bottomLeading, startRadius: 10, endRadius: 480)
        }
        .ignoresSafeArea()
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
            .foregroundStyle(.black)
    }
}

@MainActor
enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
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
        return fr(.dateTime.weekday(.wide).day().month(.wide)).capitalized(with: Date.frLocale)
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
